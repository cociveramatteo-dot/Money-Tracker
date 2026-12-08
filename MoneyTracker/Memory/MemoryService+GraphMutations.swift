import Foundation
import SQLite3

extension MemoryService {
    // MARK: - Core Graph Mutations (Private)

    struct EdgeRecord {
        let id: Int64
        let state: MemoryEdgeState
        let confirmations: Int
        let corrections: Int
        let contradictions: Int
        let firstAt: Int64
        let lastAt: Int64
        let payloadJson: String?
    }

    struct EdgeCandidateRow {
        let targetKey: String
        let targetLabel: String?
        let state: MemoryEdgeState
        let confirmations: Int
        let contradictions: Int
        let lastAt: Int64
    }

    struct RankedCandidate {
        let targetKey: String
        let targetLabel: String?
        let confidence: MemoryConfidence
        let confirmations: Int
        let lastAt: Int64
    }

    func applyExplicitCorrection(
        fromKind: MemoryNodeKind,
        fromKey: String,
        fromScope: String,
        fromLabel: String?,
        toKind: MemoryNodeKind,
        toKey: String,
        toScope: String,
        toLabel: String?,
        rel: MemoryRelation,
        context: String,
        eventId: String,
        at: Int64,
        origin: String,
        demoteSiblings: Bool,
        payload: MemoryEdgePayload?
    ) -> Bool {
        guard !eventId.isEmpty, let store = writableStore else { return false }
        do {
            return try store.inTransaction {
                let fromId = try upsertNode(store, kind: fromKind, key: fromKey, scope: fromScope, label: fromLabel, at: at)
                let toId = try upsertNode(store, kind: toKind, key: toKey, scope: toScope, label: toLabel, at: at)

                if let existing = try findEdge(store, fromId: fromId, rel: rel, context: context, toId: toId) {
                    // Idempotenza (M09/M11): se lo stesso event_id e gia registrato (anche se void o prima di un revoke), ignora.
                    if try evidenceExists(store, edgeId: existing.id, eventId: eventId) {
                        return false
                    }
                    if demoteSiblings {
                        try demoteVerifiedSiblings(store, fromId: fromId, rel: rel, context: context, exceptEdgeId: existing.id)
                    }
                    let mergedPayload = mergePayload(existing: existing.payloadJson, incoming: payload)
                    try insertEvidence(store, edgeId: existing.id, eventId: eventId, kind: .correct, at: at)
                    try store.step(
                        """
                        UPDATE edge
                        SET state = ?, corrections = corrections + 1, last_at = MAX(last_at, ?),
                            origin = ?, revision = revision + 1, payload = ?
                        WHERE id = ?;
                        """,
                        bind: { stmt in
                            MemoryStore.bindText(stmt, 1, MemoryEdgeState.verified.rawValue)
                            sqlite3_bind_int64(stmt, 2, at)
                            MemoryStore.bindText(stmt, 3, origin)
                            MemoryStore.bindText(stmt, 4, mergedPayload?.encode())
                            sqlite3_bind_int64(stmt, 5, existing.id)
                        }
                    )
                    try store.compactEvidencesIfNeeded(edgeId: existing.id)
                    return true
                }

                if demoteSiblings {
                    try demoteVerifiedSiblings(store, fromId: fromId, rel: rel, context: context, exceptEdgeId: nil)
                }
                let edgeId = try insertEdge(
                    store, fromId: fromId, toId: toId, rel: rel, context: context,
                    state: .verified, confirmations: 0, corrections: 1, contradictions: 0,
                    firstAt: at, lastAt: at, origin: origin, payload: payload
                )
                try insertEvidence(store, edgeId: edgeId, eventId: eventId, kind: .correct, at: at)
                try pruneIfNeeded(store)
                return true
            }
        } catch {
            return false
        }
    }

    func applyConfirmation(
        fromKind: MemoryNodeKind,
        fromKey: String,
        fromScope: String,
        fromLabel: String?,
        toKind: MemoryNodeKind,
        toKey: String,
        toScope: String,
        toLabel: String?,
        rel: MemoryRelation,
        context: String,
        eventId: String,
        at: Int64,
        origin: String,
        payload: MemoryEdgePayload?
    ) -> Bool {
        guard !eventId.isEmpty, let store = writableStore else { return false }
        do {
            return try store.inTransaction {
                let fromId = try upsertNode(store, kind: fromKind, key: fromKey, scope: fromScope, label: fromLabel, at: at)
                let toId = try upsertNode(store, kind: toKind, key: toKey, scope: toScope, label: toLabel, at: at)

                if let existing = try findEdge(store, fromId: fromId, rel: rel, context: context, toId: toId) {
                    // Una conferma non esplicita non puo resuscitare una lapide `revoked` (M09).
                    if existing.state == .revoked {
                        return false
                    }
                    if try evidenceExists(store, edgeId: existing.id, eventId: eventId) {
                        return false
                    }
                    try insertEvidence(store, edgeId: existing.id, eventId: eventId, kind: .confirm, at: at)
                    try store.step(
                        """
                        UPDATE edge
                        SET confirmations = confirmations + 1, last_at = MAX(last_at, ?), revision = revision + 1,
                            state = CASE WHEN state = 'void' THEN 'observed' ELSE state END
                        WHERE id = ?;
                        """,
                        bind: { stmt in
                            sqlite3_bind_int64(stmt, 1, at)
                            sqlite3_bind_int64(stmt, 2, existing.id)
                        }
                    )
                    try store.compactEvidencesIfNeeded(edgeId: existing.id)
                    return true
                }

                // §29.4.4: una conferma senza correzioni crea al piu un collegamento `observed`, mai `verified`.
                let edgeId = try insertEdge(
                    store, fromId: fromId, toId: toId, rel: rel, context: context,
                    state: .observed, confirmations: 1, corrections: 0, contradictions: 0,
                    firstAt: at, lastAt: at, origin: origin, payload: payload
                )
                try insertEvidence(store, edgeId: edgeId, eventId: eventId, kind: .confirm, at: at)
                try pruneIfNeeded(store)
                return true
            }
        } catch {
            return false
        }
    }

    func applyRevoke(
        fromKind: MemoryNodeKind,
        fromKey: String,
        fromScope: String,
        toKind: MemoryNodeKind,
        toKey: String,
        toScope: String,
        rel: MemoryRelation,
        context: String,
        eventId: String,
        at: Int64
    ) -> Bool {
        guard !eventId.isEmpty, let store = writableStore else { return false }
        do {
            return try store.inTransaction {
                guard let fromId = try findNodeId(store, kind: fromKind, key: fromKey, scope: fromScope),
                      let toId = try findNodeId(store, kind: toKind, key: toKey, scope: toScope),
                      let existing = try findEdge(store, fromId: fromId, rel: rel, context: context, toId: toId) else {
                    return false
                }
                if try evidenceExists(store, edgeId: existing.id, eventId: eventId) {
                    return false
                }
                try insertEvidence(store, edgeId: existing.id, eventId: eventId, kind: .revoke, at: at)
                try store.step(
                    "UPDATE edge SET state = ?, last_at = MAX(last_at, ?), revision = revision + 1 WHERE id = ?;",
                    bind: { stmt in
                        MemoryStore.bindText(stmt, 1, MemoryEdgeState.revoked.rawValue)
                        sqlite3_bind_int64(stmt, 2, at)
                        sqlite3_bind_int64(stmt, 3, existing.id)
                    }
                )
                try store.compactEvidencesIfNeeded(edgeId: existing.id)
                return true
            }
        } catch {
            return false
        }
    }

    /// Scrive il collegamento e restituisce l'id dell'arco, o `nil` se il collegamento non è memorizzabile.
    /// Un'etichetta sensibile non si salva: il resto (stato, attivo, verificato) sì, e l'etichetta già nota resta.
    @discardableResult
    func upsertBankAccountLinkInTransaction(
        _ store: MemoryStore,
        link incoming: BankAccountLink,
        now: Int64,
        origin: String
    ) throws -> Int64? {
        var link = incoming
        if isSensitive(link.label) { link.label = nil }
        let src = BankAccountDirectory.sourceKey(link.sourceId)
        guard BankAccountDirectory.isConcreteSource(src), !isSensitive(src),
              let suffix = link.kind.normalizedSuffix(link.suffix) else { return nil }
        let memKind = MemoryIdentifierKind(link.kind)
        let idKey = MemoryScope.identifierNodeKey(kind: memKind, suffix: suffix)
        let context = "source=\(src)"
        let state: MemoryEdgeState = {
            if !link.enabled { return .suspended }
            return link.verified ? .verified : .observed
        }()
        let ts = link.updatedAtEpochSeconds
        let nodeTs = ts > 0 ? ts : now

        let fromId = try upsertNode(store, kind: .identifier, key: idKey, scope: src, label: nil, at: nodeTs)
        let toId = try upsertNode(store, kind: .ledgerAccount, key: link.accountId.uuidString, scope: "", label: nil, at: nodeTs)

        var payload = MemoryEdgePayload()
        payload.linkId = link.id.uuidString
        payload.label = link.label
        payload.enabled = link.enabled
        payload.wasVerified = link.verified
        payload.identifierKind = memKind.rawValue
        payload.identifierSuffix = suffix
        payload.sourceId = src

        let eventId = "\(origin)|account-link|\(link.id.uuidString)|\(state.rawValue)|\(ts)"
        let evKind: MemoryEvidenceKind = origin == "legacy" ? .legacy : (link.verified ? .correct : .confirm)

        if let existing = try findEdge(store, fromId: fromId, rel: .usesAccount, context: context, toId: toId) {
            let effectiveState: MemoryEdgeState = (existing.state == .assumed && !link.verified && link.enabled) ? .assumed : state
            let merged = mergePayload(existing: existing.payloadJson, incoming: payload)
            try store.step(
                """
                UPDATE edge
                SET state = ?, last_at = ?, origin = ?, revision = revision + 1, payload = ?
                WHERE id = ?;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, effectiveState.rawValue)
                    sqlite3_bind_int64(stmt, 2, ts)
                    MemoryStore.bindText(stmt, 3, origin)
                    MemoryStore.bindText(stmt, 4, merged?.encode())
                    sqlite3_bind_int64(stmt, 5, existing.id)
                }
            )
            if !(try evidenceExists(store, edgeId: existing.id, eventId: eventId)) {
                try insertEvidence(store, edgeId: existing.id, eventId: eventId, kind: evKind, at: nodeTs)
                try store.compactEvidencesIfNeeded(edgeId: existing.id)
            }
            return existing.id
        } else {
            let edgeId = try insertEdge(
                store, fromId: fromId, toId: toId, rel: .usesAccount, context: context,
                state: state,
                confirmations: link.verified ? 0 : 1,
                corrections: link.verified ? 1 : 0,
                contradictions: 0,
                firstAt: ts, lastAt: ts, origin: origin, payload: payload
            )
            try insertEvidence(store, edgeId: edgeId, eventId: eventId, kind: evKind, at: nodeTs)
            return edgeId
        }
    }

    // MARK: - Undo & Compaction & Pruning Helpers

    func rebuildEdgeFromActiveEvidences(
        _ store: MemoryStore,
        edgeId: Int64,
        rel: String,
        previousState: String,
        payloadJson: String?
    ) throws {
        let payload = MemoryEdgePayload.decode(payloadJson)
        let baseConfirm = payload.compactedCount(.confirm)
        let baseCorrect = payload.compactedCount(.correct)
        let baseContradict = payload.compactedCount(.contradict)

        let rows = try store.query(
            "SELECT id, kind, at FROM evidence WHERE edge_id = ? AND void = 0 ORDER BY at ASC, id ASC;",
            bind: { stmt in sqlite3_bind_int64(stmt, 1, edgeId) },
            map: { stmt in
                (id: sqlite3_column_int64(stmt, 0), kind: MemoryStore.columnText(stmt, 1) ?? "", at: sqlite3_column_int64(stmt, 2))
            }
        )

        let baseline = payload.evidenceBaseline ?? [:]
        let hasEvidence = !rows.isEmpty || !baseline.isEmpty || baseConfirm + baseCorrect + baseContradict > 0
        var confirmations = baseConfirm
        var corrections = baseCorrect
        var contradictions = baseContradict
        var lastRevokeOrder = baseline["revoke"]?.position
        var lastCorrectOrder = baseline["correct"]?.position ?? (baseCorrect > 0 ? (0, 0) : nil)
        if payload.wasVerified != false, let legacy = baseline["legacy"]?.position,
           isOrderAfter(legacy, lastCorrectOrder) {
            lastCorrectOrder = legacy
        }
        var lastContradictOrder = baseline["contradict"]?.position ?? (baseContradict > 0 ? (0, 0) : nil)
        let lastAt = max(rows.last?.at ?? 0, baseline.values.map(\.at).max() ?? 0)

        for row in rows {
            let ord = (row.at, row.id)
            switch row.kind {
            case MemoryEvidenceKind.confirm.rawValue:
                confirmations += 1
            case MemoryEvidenceKind.correct.rawValue:
                corrections += 1
                if isOrderAfter(ord, lastCorrectOrder) { lastCorrectOrder = ord }
            case MemoryEvidenceKind.legacy.rawValue:
                if payload.wasVerified != false, isOrderAfter(ord, lastCorrectOrder) { lastCorrectOrder = ord }
            case MemoryEvidenceKind.contradict.rawValue:
                contradictions += 1
                if isOrderAfter(ord, lastContradictOrder) { lastContradictOrder = ord }
            case MemoryEvidenceKind.revoke.rawValue:
                if isOrderAfter(ord, lastRevokeOrder) { lastRevokeOrder = ord }
            default:
                break
            }
        }

        let newState: MemoryEdgeState = {
            if !hasEvidence { return .void }
            if let rev = lastRevokeOrder, isOrderAfter(rev, lastCorrectOrder) {
                return .revoked
            }
            if rel == MemoryRelation.usesAccount.rawValue,
               let con = lastContradictOrder, isOrderAfter(con, lastCorrectOrder) {
                return .suspended
            }
            if lastCorrectOrder != nil {
                return .verified
            }
            if previousState == MemoryEdgeState.assumed.rawValue {
                return .assumed
            }
            return .observed
        }()

        try store.step(
            """
            UPDATE edge
            SET state = ?, confirmations = ?, corrections = ?, contradictions = ?,
                last_at = ?, revision = revision + 1
            WHERE id = ?;
            """,
            bind: { stmt in
                MemoryStore.bindText(stmt, 1, newState.rawValue)
                sqlite3_bind_int(stmt, 2, Int32(confirmations))
                sqlite3_bind_int(stmt, 3, Int32(corrections))
                sqlite3_bind_int(stmt, 4, Int32(contradictions))
                sqlite3_bind_int64(stmt, 5, lastAt)
                sqlite3_bind_int64(stmt, 6, edgeId)
            }
        )
    }

    func reconcileExclusiveVerifiedGroup(_ store: MemoryStore, fromId: Int64, rel: String, context: String) throws {
        let edges = try store.query(
            """
            SELECT e.id, e.state, e.payload,
                   ev.at, ev.id
            FROM edge e
            LEFT JOIN evidence ev ON ev.id = (
                SELECT id FROM evidence
                WHERE edge_id = e.id AND void = 0 AND kind IN ('correct', 'legacy')
                ORDER BY at DESC, id DESC LIMIT 1
            )
            WHERE e.from_id = ? AND e.rel = ? AND e.context = ? AND e.state IN ('verified', 'observed');
            """,
            bind: { stmt in
                sqlite3_bind_int64(stmt, 1, fromId)
                MemoryStore.bindText(stmt, 2, rel)
                MemoryStore.bindText(stmt, 3, context)
            },
            map: { stmt in
                let payload = MemoryEdgePayload.decode(MemoryStore.columnText(stmt, 2))
                let compacted = payload.evidenceBaseline ?? [:]
                var orders = [compacted["correct"]?.position]
                if payload.wasVerified != false { orders.append(compacted["legacy"]?.position) }
                if let at = MemoryStore.columnInt64(stmt, 3) {
                    orders.append((at, sqlite3_column_int64(stmt, 4)))
                }
                if payload.compactedCorrections ?? 0 > 0 { orders.append((0, 0)) }
                return (
                    id: sqlite3_column_int64(stmt, 0),
                    state: MemoryStore.columnText(stmt, 1) ?? "",
                    correction: orders.compactMap { $0 }.max(by: <)
                )
            }
        )

        let choices = edges.compactMap { item in item.correction.map { (id: item.id, order: $0) } }
        guard let winner = choices.max(by: { ($0.order.0, $0.order.1, $0.id) < ($1.order.0, $1.order.1, $1.id) }) else { return }

        for item in edges {
            if item.id == winner.id {
                if item.state != MemoryEdgeState.verified.rawValue {
                    try store.step("UPDATE edge SET state = ?, revision = revision + 1 WHERE id = ?;") { stmt in
                        MemoryStore.bindText(stmt, 1, MemoryEdgeState.verified.rawValue)
                        sqlite3_bind_int64(stmt, 2, item.id)
                    }
                }
            } else if item.state == MemoryEdgeState.verified.rawValue {
                try store.step("UPDATE edge SET state = ?, revision = revision + 1 WHERE id = ?;") { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryEdgeState.observed.rawValue)
                    sqlite3_bind_int64(stmt, 2, item.id)
                }
            }
        }
    }

    func pruneIfNeeded(_ store: MemoryStore) throws {
        let excessEdges = try countTable(store, "edge") - limits.maxEdges
        let excessNodes = try countTable(store, "node") - limits.maxNodes
        guard excessEdges > 0 || excessNodes > 0 else { return }
        if excessNodes > 0 { try removeOrphanNodes(store) }
        let excess = max(excessEdges, try countTable(store, "node") - limits.maxNodes)
        guard excess > 0 else { return }

        // §29.5: ascending recency puts stale observations first. Voided links have last_at = 0.
        try store.step(
            """
            DELETE FROM edge WHERE id IN (
                SELECT id FROM edge WHERE state IN ('observed', 'void')
                ORDER BY last_at, id LIMIT ?
            );
            """,
            bind: { stmt in sqlite3_bind_int64(stmt, 1, Int64(excess)) }
        )
        try removeOrphanNodes(store)
    }

    func removeOrphanNodes(_ store: MemoryStore) throws {
        try store.execute("""
            DELETE FROM node WHERE NOT EXISTS (SELECT 1 FROM edge WHERE from_id = node.id)
                               AND NOT EXISTS (SELECT 1 FROM edge WHERE to_id = node.id);
            """)
    }

}
