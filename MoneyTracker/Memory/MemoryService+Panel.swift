import Foundation
import SQLite3

// MARK: - Settings presentation
extension MemoryService {
    func panelSnapshot() -> MemoryPanelSnapshot {
        guard let store = readableStore, let entries = try? panelEntries(store) else {
            return MemoryPanelSnapshot(scope: scope, available: false, bytes: 0, entries: [])
        }
        let sizes = ["", "-wal", "-shm"].reduce(Int64(0)) { total, suffix in
            let attributes = try? FileManager.default.attributesOfItem(atPath: databaseURL().path + suffix)
            return total + ((attributes?[.size] as? NSNumber)?.int64Value ?? 0)
        }
        return MemoryPanelSnapshot(scope: scope, available: store.isWritable, bytes: sizes, entries: entries)
    }

    private func panelEntries(_ store: MemoryStore) throws -> [MemoryPanelEntry] {
        let edges = try store.query(
            """
            SELECT e.id,e.rel,a.scope,a.key,b.key,b.label,e.state,e.confirmations,e.corrections,e.last_at,
                   e.payload,(SELECT CASE WHEN ev.event_id GLOB 'memory-panel:*' THEN ev.at END
                       FROM evidence ev WHERE ev.edge_id=e.id AND ev.void=0 AND ev.kind='revoke'
                       ORDER BY ev.at DESC,ev.id DESC LIMIT 1),
                   (SELECT MIN(ev.at) FROM evidence ev WHERE ev.edge_id=e.id AND ev.void=0 AND ev.kind='correct')
            FROM edge e JOIN node a ON a.id=e.from_id JOIN node b ON b.id=e.to_id
            WHERE e.state != 'void' AND e.rel IN ('uses_account','titled','categorized','transfer_pair','alias_of_person','self')
              AND (e.rel != 'uses_account' OR a.kind='identifier')
            ORDER BY e.last_at DESC,e.id;
            """,
            map: { stmt -> MemoryPanelEntry? in
                let text = { MemoryStore.columnText(stmt, $0) ?? "" }
                let kind: MemoryPanelEntry.Kind
                switch text(1) {
                case "uses_account": kind = .accounts
                case "titled", "categorized": kind = .names
                case "transfer_pair": kind = .transfers
                case "alias_of_person", "self": kind = .people
                default: return nil
                }
                let deletedAt = MemoryStore.columnInt64(stmt, 11)
                let state = text(6)
                guard state != "revoked" || deletedAt != nil else { return nil }
                let payload = MemoryEdgePayload.decode(text(10))
                let displayState = state != "revoked" && payload.enabled == false ? "suspended" : state
                return MemoryPanelEntry(
                    id: "edge:\(text(0))", kind: kind, relation: text(1), source: payload.sourceId ?? text(2),
                    from: text(3), target: text(4), label: MemoryStore.columnText(stmt, 5), state: displayState,
                    confirmations: Int(text(7)) ?? 0, corrections: Int(text(8)) ?? 0,
                    at: MemoryStore.columnInt64(stmt, 12) ?? sqlite3_column_int64(stmt, 9),
                    deletedAt: state == "revoked" ? deletedAt : nil, detail: nil
                )
            }
        ).compactMap { $0 }

        let formats = try panelRows(store, table: .format, clause: "ORDER BY state='consolidated' DESC, confirmations DESC")
        let sources = Dictionary(grouping: formats, by: { $0[0] ?? "" })
        let formatEntries = sources.keys.sorted().compactMap { source in
            sources[source]?.first.map { MemoryPanelRemoval.formatEntry($0, id: "format:\(source)", count: sources[source]?.count ?? 0) }
        }
        let ignoreEntries = try panelRows(store, table: .ignore, clause: "ORDER BY created_at DESC").map {
            MemoryPanelRemoval.ignoreEntry($0, id: "ignore:\($0[0] ?? ""):\($0[1] ?? "")")
        }
        let deleted = try store.query(
            "SELECT value FROM meta WHERE key GLOB 'memory-panel-deleted:*';",
            map: { MemoryStore.columnText($0, 0) ?? "" }
        ).compactMap { (try? JSONDecoder().decode(MemoryPanelRemoval.self, from: Data($0.utf8)))?.entry() }
        return edges + formatEntries + ignoreEntries + deleted
    }

    private func panelRows(
        _ store: MemoryStore, table: MemoryPanelRemoval.Table, clause: String, arguments: [String] = []
    ) throws -> [[String?]] {
        try store.query("SELECT \(table.columns) FROM \(table.rawValue) \(clause);", bind: { stmt in
            for (index, value) in arguments.enumerated() {
                MemoryStore.bindText(stmt, Int32(index + 1), value)
            }
        }, map: { stmt in
            (0..<sqlite3_column_count(stmt)).map { MemoryStore.columnText(stmt, $0) }
        })
    }

    func panelDelete(_ entry: MemoryPanelEntry, scope expectedScope: String) -> Bool {
        guard expectedScope == scope, let store = writableStore else { return false }
        let at = Int64(Date().timeIntervalSince1970)
        let eventID = "memory-panel:" + UUID().uuidString
        if entry.id.hasPrefix("edge:") {
            guard let edgeId = Int64(entry.id.dropFirst(5)),
                  let record = try? store.query(
                    """
                    SELECT a.kind,a.key,a.scope,b.kind,b.key,b.scope,e.rel,e.context,e.state
                    FROM edge e JOIN node a ON a.id=e.from_id JOIN node b ON b.id=e.to_id
                    WHERE e.id=? AND e.rel=? AND a.key=? AND b.key=? AND e.state NOT IN ('revoked','void');
                    """,
                    bind: {
                        sqlite3_bind_int64($0, 1, edgeId)
                        MemoryStore.bindText($0, 2, entry.relation)
                        MemoryStore.bindText($0, 3, entry.from)
                        MemoryStore.bindText($0, 4, entry.target)
                    },
                    map: { stmt in (0..<9).map { MemoryStore.columnText(stmt, $0) ?? "" } }
                  ).first,
                  let from = MemoryNodeKind(rawValue: record[0]), let to = MemoryNodeKind(rawValue: record[3]),
                  let relation = MemoryRelation(rawValue: record[6]) else { return false }
            // The iOS graph records a Wallet assumption as confirmation evidence.
            let revokeEvent = record[8] == "assumed" ? "memory-panel:assumed:" + UUID().uuidString : eventID
            return applyRevoke(
                fromKind: from, fromKey: record[1], fromScope: record[2],
                toKind: to, toKey: record[4], toScope: record[5], rel: relation, context: record[7],
                eventId: revokeEvent, at: at
            )
        }

        let table: MemoryPanelRemoval.Table = entry.kind == .formats ? .format : .ignore
        let signature = String(entry.id.dropFirst("ignore:\(entry.source):".count))
        let filter = table == .format ? "source_key=?" : "source_key=? AND signature=?"
        let args = table == .format ? [entry.source] : [entry.source, signature]
        do {
            return try store.inTransaction {
                let rows = try panelRows(store, table: table, clause: "WHERE " + filter, arguments: args)
                guard !rows.isEmpty else { return false }
                let removal = MemoryPanelRemoval(id: eventID, table: table, at: at, rows: rows)
                let value = String(decoding: try JSONEncoder().encode(removal), as: UTF8.self)
                try store.setMeta(MemoryPanelRemoval.prefix + eventID, value: value)
                if table == .ignore {
                    guard removeIgnoreSignature(sourceKey: entry.source, signature: signature) else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                } else {
                    try store.step("DELETE FROM format_template WHERE source_key=?;") {
                        MemoryStore.bindText($0, 1, entry.source)
                    }
                }
                try store.step(
                    """
                    DELETE FROM meta WHERE key IN (SELECT key FROM meta WHERE key GLOB 'memory-panel-deleted:*'
                    ORDER BY rowid DESC LIMIT -1 OFFSET 20);
                    """
                )
                return true
            }
        } catch { return false }
    }

    func panelRestore(_ entry: MemoryPanelEntry, scope expectedScope: String) -> Bool {
        guard expectedScope == scope, let store = writableStore else { return false }
        if entry.id.hasPrefix("edge:") {
            guard let edgeId = Int64(entry.id.dropFirst(5)),
                  let eventID = try? store.query(
                    """
                    SELECT ev.event_id FROM evidence ev JOIN edge e ON e.id=ev.edge_id
                    WHERE ev.edge_id=? AND ev.kind='revoke' AND ev.void=0 AND e.state='revoked'
                    ORDER BY ev.at DESC,ev.id DESC LIMIT 1;
                    """, bind: { sqlite3_bind_int64($0, 1, edgeId) },
                    map: { MemoryStore.columnText($0, 0) ?? "" }
                  ).first, eventID.hasPrefix("memory-panel:") else { return false }
            return undo(eventId: eventID, restoringAssumedEdge: eventID.hasPrefix("memory-panel:assumed:") ? edgeId : nil)
        }

        let key = MemoryPanelRemoval.prefix + entry.id
        guard let value = store.getMeta(key),
              let removal = try? JSONDecoder().decode(MemoryPanelRemoval.self, from: Data(value.utf8)) else { return false }
        do {
            try store.inTransaction {
                let table = removal.table
                for row in removal.rows {
                    try store.step("INSERT OR IGNORE INTO \(table.rawValue)(\(table.columns)) VALUES (\(table.placeholders));") { stmt in
                        for (index, value) in row.enumerated() {
                            MemoryStore.bindText(stmt, Int32(index + 1), value)
                        }
                    }
                }
                try store.step("DELETE FROM meta WHERE key=?;") { MemoryStore.bindText($0, 1, key) }
            }
            return true
        } catch { return false }
    }

    func panelRebuildHistory(_ entries: [MemoryHistoryEntry], fingerprint: String, scope expectedScope: String) {
        guard expectedScope == scope else { return }
        _ = rebuildHistoryIndex(entries: entries, fingerprint: fingerprint)
    }

    func panelForgetAll(scope expectedScope: String) -> Bool {
        guard expectedScope == scope, writableStore != nil else { return false }
        forgetAll()
        return store?.isWritable == true && store?.getMeta("legacy_import_v1") == "forgotten"
    }
}
