import Foundation
import SQLite3

extension MemoryService {
    // MARK: - Graph Learning APIs (§29.4, §29.5)

    @discardableResult
    func correctAccount(
        sourceKey: String,
        kind: MemoryIdentifierKind,
        suffix: String,
        accountId: String,
        eventId: String,
        at: Int64,
        label: String? = nil,
        linkId: String? = nil,
        origin: String = "user"
    ) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        let idKey = MemoryScope.identifierNodeKey(kind: kind, suffix: suffix)
        guard !src.isEmpty, !accountId.isEmpty,
              !isSensitive(src), !isSensitive(suffix), !isSensitive(label) else { return false }
        var payload = MemoryEdgePayload()
        payload.linkId = linkId
        payload.label = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        payload.enabled = true
        payload.wasVerified = true
        payload.identifierKind = kind.rawValue
        payload.identifierSuffix = suffix.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        payload.sourceId = src
        return applyExplicitCorrection(
            fromKind: .identifier, fromKey: idKey, fromScope: src, fromLabel: label,
            toKind: .ledgerAccount, toKey: accountId, toScope: "", toLabel: nil,
            rel: .usesAccount, context: "source=\(src)",
            eventId: eventId, at: at, origin: origin,
            demoteSiblings: false, payload: payload
        )
    }

    @discardableResult
    func confirmAccount(
        sourceKey: String,
        kind: MemoryIdentifierKind,
        suffix: String,
        accountId: String,
        eventId: String,
        at: Int64,
        origin: String = "confirm"
    ) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        let idKey = MemoryScope.identifierNodeKey(kind: kind, suffix: suffix)
        guard !src.isEmpty, !accountId.isEmpty, !isSensitive(src), !isSensitive(suffix) else { return false }
        var payload = MemoryEdgePayload()
        payload.enabled = true
        payload.identifierKind = kind.rawValue
        payload.identifierSuffix = suffix.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        payload.sourceId = src
        return applyConfirmation(
            fromKind: .identifier, fromKey: idKey, fromScope: src, fromLabel: nil,
            toKind: .ledgerAccount, toKey: accountId, toScope: "", toLabel: nil,
            rel: .usesAccount, context: "source=\(src)",
            eventId: eventId, at: at, origin: origin, payload: payload
        )
    }

    @discardableResult
    func recordAssumedAccount(
        sourceKey: String,
        kind: MemoryIdentifierKind,
        suffix: String,
        accountId: String,
        eventId: String,
        at: Int64,
        origin: String = "wallet"
    ) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        let idKey = MemoryScope.identifierNodeKey(kind: kind, suffix: suffix)
        guard !src.isEmpty, !accountId.isEmpty, !isSensitive(src), !isSensitive(suffix) else { return false }
        guard let store = writableStore else { return false }
        let context = "source=\(src)"
        var payload = MemoryEdgePayload()
        payload.enabled = true
        payload.identifierKind = kind.rawValue
        payload.identifierSuffix = suffix.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        payload.sourceId = src

        do {
            return try store.inTransaction {
                let fromId = try upsertNode(store, kind: .identifier, key: idKey, scope: src, label: nil, at: at)
                let toId = try upsertNode(store, kind: .ledgerAccount, key: accountId, scope: "", label: nil, at: at)
                if let existing = try findEdge(store, fromId: fromId, rel: .usesAccount, context: context, toId: toId) {
                    if existing.state == .verified || existing.state == .revoked {
                        return false
                    }
                    if try evidenceExists(store, edgeId: existing.id, eventId: eventId) {
                        return false
                    }
                    try insertEvidence(store, edgeId: existing.id, eventId: eventId, kind: .confirm, at: at)
                    try store.step(
                        "UPDATE edge SET state = ?, confirmations = confirmations + 1, last_at = MAX(last_at, ?), revision = revision + 1 WHERE id = ?;",
                        bind: { stmt in
                            MemoryStore.bindText(stmt, 1, MemoryEdgeState.assumed.rawValue)
                            sqlite3_bind_int64(stmt, 2, at)
                            sqlite3_bind_int64(stmt, 3, existing.id)
                        }
                    )
                    try store.compactEvidencesIfNeeded(edgeId: existing.id)
                    return true
                }
                let edgeId = try insertEdge(
                    store, fromId: fromId, toId: toId, rel: .usesAccount, context: context,
                    state: .assumed, confirmations: 1, corrections: 0, contradictions: 0,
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

    /// Contraddizione sul conto (§29.5): il collegamento `verified` precedente verso un conto diverso passa a `suspended`.
    @discardableResult
    func contradictAccount(
        sourceKey: String,
        kind: MemoryIdentifierKind,
        suffix: String,
        chosenAccountId: String,
        eventId: String,
        at: Int64
    ) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        let idKey = MemoryScope.identifierNodeKey(kind: kind, suffix: suffix)
        guard !src.isEmpty, !chosenAccountId.isEmpty else { return false }
        guard let store = writableStore else { return false }
        let context = "source=\(src)"

        do {
            return try store.inTransaction {
                guard let fromId = try findNodeId(store, kind: .identifier, key: idKey, scope: src) else { return false }
                let rows = try store.query(
                    """
                    SELECT e.id, n.key
                    FROM edge e
                    JOIN node n ON n.id = e.to_id
                    WHERE e.from_id = ? AND e.rel = ? AND e.context = ? AND e.state = ?;
                    """,
                    bind: { stmt in
                        sqlite3_bind_int64(stmt, 1, fromId)
                        MemoryStore.bindText(stmt, 2, MemoryRelation.usesAccount.rawValue)
                        MemoryStore.bindText(stmt, 3, context)
                        MemoryStore.bindText(stmt, 4, MemoryEdgeState.verified.rawValue)
                    },
                    map: { stmt in
                        (sqlite3_column_int64(stmt, 0), MemoryStore.columnText(stmt, 1) ?? "")
                    }
                )
                var changed = false
                for (edgeId, targetAccountId) in rows where targetAccountId != chosenAccountId {
                    if try evidenceExists(store, edgeId: edgeId, eventId: eventId) { continue }
                    try insertEvidence(store, edgeId: edgeId, eventId: eventId, kind: .contradict, at: at)
                    try store.step(
                        """
                        UPDATE edge
                        SET state = ?, contradictions = contradictions + 1, last_at = MAX(last_at, ?), revision = revision + 1
                        WHERE id = ?;
                        """,
                        bind: { stmt in
                            MemoryStore.bindText(stmt, 1, MemoryEdgeState.suspended.rawValue)
                            sqlite3_bind_int64(stmt, 2, at)
                            sqlite3_bind_int64(stmt, 3, edgeId)
                        }
                    )
                    try store.compactEvidencesIfNeeded(edgeId: edgeId)
                    changed = true
                }
                return changed
            }
        } catch {
            return false
        }
    }

    @discardableResult
    func revokeAccount(
        sourceKey: String,
        kind: MemoryIdentifierKind,
        suffix: String,
        accountId: String,
        eventId: String,
        at: Int64
    ) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        let idKey = MemoryScope.identifierNodeKey(kind: kind, suffix: suffix)
        return applyRevoke(
            fromKind: .identifier, fromKey: idKey, fromScope: src,
            toKind: .ledgerAccount, toKey: accountId, toScope: "",
            rel: .usesAccount, context: "source=\(src)",
            eventId: eventId, at: at
        )
    }

    @discardableResult
    func correctCategory(
        counterpartyKey: String,
        direction: BankMovementDirection,
        categoryId: String,
        categoryLabel: String? = nil,
        eventId: String,
        at: Int64,
        origin: String = "user"
    ) -> Bool {
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        guard !cp.isEmpty, !categoryId.isEmpty, direction != .unknown,
              !isSensitive(cp), !isSensitive(categoryLabel) else { return false }
        return applyExplicitCorrection(
            fromKind: .counterparty, fromKey: cp, fromScope: "", fromLabel: nil,
            toKind: .category, toKey: categoryId, toScope: "", toLabel: categoryLabel,
            rel: .categorized, context: "dir=\(direction.rawValue)",
            eventId: eventId, at: at, origin: origin,
            demoteSiblings: true, payload: nil
        )
    }

    @discardableResult
    func confirmCategory(
        counterpartyKey: String,
        direction: BankMovementDirection,
        categoryId: String,
        categoryLabel: String? = nil,
        eventId: String,
        at: Int64,
        origin: String = "confirm"
    ) -> Bool {
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        guard !cp.isEmpty, !categoryId.isEmpty, direction != .unknown,
              !isSensitive(cp), !isSensitive(categoryLabel) else { return false }
        return applyConfirmation(
            fromKind: .counterparty, fromKey: cp, fromScope: "", fromLabel: nil,
            toKind: .category, toKey: categoryId, toScope: "", toLabel: categoryLabel,
            rel: .categorized, context: "dir=\(direction.rawValue)",
            eventId: eventId, at: at, origin: origin, payload: nil
        )
    }

    @discardableResult
    func revokeCategory(
        counterpartyKey: String,
        direction: BankMovementDirection,
        categoryId: String,
        eventId: String,
        at: Int64
    ) -> Bool {
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        return applyRevoke(
            fromKind: .counterparty, fromKey: cp, fromScope: "",
            toKind: .category, toKey: categoryId, toScope: "",
            rel: .categorized, context: "dir=\(direction.rawValue)",
            eventId: eventId, at: at
        )
    }

    @discardableResult
    func correctTitle(
        counterpartyKey: String,
        title: String,
        eventId: String,
        at: Int64,
        origin: String = "user"
    ) -> Bool {
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleKey = MemoryScope.normalizedKey(trimmedTitle)
        guard !cp.isEmpty, !titleKey.isEmpty, !isSensitive(cp), !isSensitive(trimmedTitle) else { return false }
        return applyExplicitCorrection(
            fromKind: .counterparty, fromKey: cp, fromScope: "", fromLabel: nil,
            toKind: .phrase, toKey: titleKey, toScope: "title", toLabel: trimmedTitle,
            rel: .titled, context: "",
            eventId: eventId, at: at, origin: origin,
            demoteSiblings: true, payload: nil
        )
    }

    @discardableResult
    func confirmTitle(
        counterpartyKey: String,
        title: String,
        eventId: String,
        at: Int64,
        origin: String = "confirm"
    ) -> Bool {
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleKey = MemoryScope.normalizedKey(trimmedTitle)
        guard !cp.isEmpty, !titleKey.isEmpty, !isSensitive(cp), !isSensitive(trimmedTitle) else { return false }
        return applyConfirmation(
            fromKind: .counterparty, fromKey: cp, fromScope: "", fromLabel: nil,
            toKind: .phrase, toKey: titleKey, toScope: "title", toLabel: trimmedTitle,
            rel: .titled, context: "",
            eventId: eventId, at: at, origin: origin, payload: nil
        )
    }

    @discardableResult
    func revokeTitle(
        counterpartyKey: String,
        title: String,
        eventId: String,
        at: Int64
    ) -> Bool {
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        let titleKey = MemoryScope.normalizedKey(title)
        return applyRevoke(
            fromKind: .counterparty, fromKey: cp, fromScope: "",
            toKind: .phrase, toKey: titleKey, toScope: "title",
            rel: .titled, context: "",
            eventId: eventId, at: at
        )
    }

    @discardableResult
    func correctTransferPair(
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String? = nil,
        eventId: String,
        at: Int64,
        origin: String = "user"
    ) -> Bool {
        guard !debitAccountId.isEmpty, !creditAccountId.isEmpty, debitAccountId != creditAccountId else { return false }
        let cp = counterpartyKey.map(MemoryScope.normalizedKey) ?? ""
        guard !isSensitive(cp) else { return false }
        let context = cp.isEmpty ? "" : "cp=\(cp)"
        return applyExplicitCorrection(
            fromKind: .ledgerAccount, fromKey: debitAccountId, fromScope: "", fromLabel: nil,
            toKind: .ledgerAccount, toKey: creditAccountId, toScope: "", toLabel: nil,
            rel: .transferPair, context: context,
            eventId: eventId, at: at, origin: origin,
            demoteSiblings: false, payload: nil
        )
    }

    @discardableResult
    func confirmTransferPair(
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String? = nil,
        eventId: String,
        at: Int64,
        origin: String = "confirm"
    ) -> Bool {
        guard !debitAccountId.isEmpty, !creditAccountId.isEmpty, debitAccountId != creditAccountId else { return false }
        let cp = counterpartyKey.map(MemoryScope.normalizedKey) ?? ""
        guard !isSensitive(cp) else { return false }
        let context = cp.isEmpty ? "" : "cp=\(cp)"
        return applyConfirmation(
            fromKind: .ledgerAccount, fromKey: debitAccountId, fromScope: "", fromLabel: nil,
            toKind: .ledgerAccount, toKey: creditAccountId, toScope: "", toLabel: nil,
            rel: .transferPair, context: context,
            eventId: eventId, at: at, origin: origin, payload: nil
        )
    }

    @discardableResult
    func revokeTransferPair(
        debitAccountId: String,
        creditAccountId: String,
        counterpartyKey: String? = nil,
        eventId: String,
        at: Int64
    ) -> Bool {
        let cp = counterpartyKey.map(MemoryScope.normalizedKey) ?? ""
        let context = cp.isEmpty ? "" : "cp=\(cp)"
        return applyRevoke(
            fromKind: .ledgerAccount, fromKey: debitAccountId, fromScope: "",
            toKind: .ledgerAccount, toKey: creditAccountId, toScope: "",
            rel: .transferPair, context: context,
            eventId: eventId, at: at
        )
    }

    /// Annulla subito dopo conferma (§29.4.6, M05): marca le evidenze `void = 1` e ricalcola stato/contatori.
    @discardableResult
    func undo(eventId: String, restoringAssumedEdge: Int64? = nil) -> Bool {
        guard !eventId.isEmpty, let store = writableStore else { return false }
        do {
            return try store.inTransaction {
                struct AffectedEdge {
                    let edgeId: Int64
                    let fromId: Int64
                    let rel: String
                    let context: String
                    let currentState: String
                    let payloadJson: String?
                }

                let affected = try store.query(
                    """
                    SELECT DISTINCT e.id, e.from_id, e.rel, e.context, e.state, e.payload
                    FROM evidence ev
                    JOIN edge e ON e.id = ev.edge_id
                    WHERE ev.event_id = ? AND ev.void = 0;
                    """,
                    bind: { stmt in
                        MemoryStore.bindText(stmt, 1, eventId)
                    },
                    map: { stmt in
                        AffectedEdge(
                            edgeId: sqlite3_column_int64(stmt, 0),
                            fromId: sqlite3_column_int64(stmt, 1),
                            rel: MemoryStore.columnText(stmt, 2) ?? "",
                            context: MemoryStore.columnText(stmt, 3) ?? "",
                            currentState: MemoryStore.columnText(stmt, 4) ?? "",
                            payloadJson: MemoryStore.columnText(stmt, 5)
                        )
                    }
                )
                guard !affected.isEmpty else { return false }

                try store.step(
                    "UPDATE evidence SET void = 1 WHERE event_id = ? AND void = 0;",
                    bind: { stmt in MemoryStore.bindText(stmt, 1, eventId) }
                )

                struct SiblingGroup: Hashable {
                    let fromId: Int64
                    let rel: String
                    let context: String
                }
                var groupsToReconcile = Set<SiblingGroup>()

                for item in affected {
                    groupsToReconcile.insert(SiblingGroup(fromId: item.fromId, rel: item.rel, context: item.context))
                    try rebuildEdgeFromActiveEvidences(
                        store,
                        edgeId: item.edgeId,
                        rel: item.rel,
                        previousState: item.edgeId == restoringAssumedEdge ? MemoryEdgeState.assumed.rawValue : item.currentState,
                        payloadJson: item.payloadJson
                    )
                }

                // Per categoria e titolo, se l'arco verificato e stato rimosso, ripristina il precedente arco con `correct` attivo.
                for group in groupsToReconcile where group.rel == MemoryRelation.categorized.rawValue || group.rel == MemoryRelation.titled.rawValue {
                    try reconcileExclusiveVerifiedGroup(store, fromId: group.fromId, rel: group.rel, context: group.context)
                }
                return true
            }
        } catch {
            return false
        }
    }

    // MARK: - Query APIs (§29.5, §29.10)

    func suggestAccount(
        sourceKey: String,
        kind: MemoryIdentifierKind,
        suffix: String,
        activeAccountIds: Set<String>,
        now: Int64
    ) -> MemoryAccountSuggestion {
        guard let store = readableStore else { return .empty }
        let src = MemoryScope.normalizedKey(sourceKey)
        let idKey = MemoryScope.identifierNodeKey(kind: kind, suffix: suffix)
        guard !src.isEmpty, !activeAccountIds.isEmpty else { return .empty }
        let context = "source=\(src)"

        do {
            guard let fromId = try findNodeId(store, kind: .identifier, key: idKey, scope: src) else { return .empty }
            let rows = try queryEdgeCandidates(store, fromId: fromId, rel: .usesAccount, context: context)
            let active = rows.filter { row in
                row.state != .suspended && row.state != .revoked && activeAccountIds.contains(row.targetKey)
            }
            let verifiedAccounts = Set(active.filter { $0.state == .verified }.map(\.targetKey))
            if verifiedAccounts.count > 1 {
                return MemoryAccountSuggestion(topAccountId: nil, topState: nil, conflict: true, orderedAccountIds: [])
            }
            let ranked = rankCandidates(active, now: now)
            guard let top = ranked.first else { return .empty }
            return MemoryAccountSuggestion(
                topAccountId: top.targetKey,
                topState: top.confidence,
                conflict: false,
                orderedAccountIds: ranked.map(\.targetKey)
            )
        } catch {
            return .empty
        }
    }

    func suggestCategory(
        counterpartyKey: String,
        direction: BankMovementDirection,
        validCategoryIds: Set<String>,
        now: Int64
    ) -> MemoryCategorySuggestion {
        guard let store = readableStore, direction != .unknown, !validCategoryIds.isEmpty else { return .empty }
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        guard !cp.isEmpty else { return .empty }
        let context = "dir=\(direction.rawValue)"

        do {
            var ranked: [(key: String, confidence: MemoryConfidence)] = []
            if let fromId = try findNodeId(store, kind: .counterparty, key: cp, scope: "") {
                let rows = try queryEdgeCandidates(store, fromId: fromId, rel: .categorized, context: context)
                    .filter { $0.state != .suspended && $0.state != .revoked && validCategoryIds.contains($0.targetKey) }
                ranked = rankCandidates(rows, now: now).map { ($0.targetKey, $0.confidence) }
            }
            var seen = Set(ranked.map(\.key))

            // Ripiego/integrazione dallo storico S12 (mai promosso a `verified`, §29.4.5, M18)
            let historyRows = try store.query(
                """
                SELECT category_id, SUM(count) AS total_count, MAX(last_at) AS max_last_at
                FROM history_index
                WHERE counterparty_key = ? AND direction = ? AND category_id != ''
                GROUP BY category_id
                ORDER BY total_count DESC, max_last_at DESC, category_id ASC;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, cp)
                    MemoryStore.bindText(stmt, 2, direction.rawValue)
                },
                map: { stmt in
                    MemoryStore.columnText(stmt, 0) ?? ""
                }
            )
            for catId in historyRows where validCategoryIds.contains(catId) && !seen.contains(catId) {
                seen.insert(catId)
                ranked.append((catId, .history))
            }

            guard let top = ranked.first else { return .empty }
            return MemoryCategorySuggestion(
                topCategoryId: top.key,
                topState: top.confidence,
                orderedCategoryIds: ranked.map(\.key)
            )
        } catch {
            return .empty
        }
    }

    func suggestTitle(
        counterpartyKey: String,
        now: Int64
    ) -> MemoryTitleSuggestion {
        guard let store = readableStore else { return .empty }
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        guard !cp.isEmpty else { return .empty }

        do {
            guard let fromId = try findNodeId(store, kind: .counterparty, key: cp, scope: "") else { return .empty }
            let rows = try queryEdgeCandidates(store, fromId: fromId, rel: .titled, context: "")
                .filter { $0.state != .suspended && $0.state != .revoked }
            let ranked = rankCandidates(rows, now: now)
            guard let top = ranked.first else { return .empty }
            let display = (top.targetLabel?.isEmpty == false ? top.targetLabel : nil) ?? top.targetKey
            return MemoryTitleSuggestion(topTitle: display, topState: top.confidence)
        } catch {
            return .empty
        }
    }

    func pairTransfer(
        debitAccountId: String,
        counterpartyKey: String? = nil,
        activeAccountIds: Set<String>,
        now: Int64
    ) -> MemoryTransferPairSuggestion {
        guard let store = readableStore, !debitAccountId.isEmpty, !activeAccountIds.isEmpty else { return .empty }
        let cp = counterpartyKey.map(MemoryScope.normalizedKey) ?? ""

        do {
            guard let fromId = try findNodeId(store, kind: .ledgerAccount, key: debitAccountId, scope: "") else {
                return .empty
            }
            var rows: [EdgeCandidateRow] = []
            if !cp.isEmpty {
                rows = try queryEdgeCandidates(store, fromId: fromId, rel: .transferPair, context: "cp=\(cp)")
                    .filter { $0.state != .suspended && $0.state != .revoked && activeAccountIds.contains($0.targetKey) && $0.targetKey != debitAccountId }
            }
            if rows.isEmpty {
                rows = try queryEdgeCandidates(store, fromId: fromId, rel: .transferPair, context: "")
                    .filter { $0.state != .suspended && $0.state != .revoked && activeAccountIds.contains($0.targetKey) && $0.targetKey != debitAccountId }
            }
            let ranked = rankCandidates(rows, now: now)
            guard let top = ranked.first else { return .empty }
            return MemoryTransferPairSuggestion(
                topCreditAccountId: top.targetKey,
                topState: top.confidence,
                orderedCreditAccountIds: ranked.map(\.targetKey)
            )
        } catch {
            return .empty
        }
    }

}
