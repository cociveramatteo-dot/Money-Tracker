import Foundation
import SQLite3
import SwiftData

/// Servizio centrale di memoria di sistema S-83n (§29).
/// - Un solo scrittore (l'app in primo piano); gli App Intent aprono istanze `readOnly`.
/// - Isolato per account tramite `memory-v1-<scope>.sqlite`.
/// - Modalita demo: tutte le letture restituiscono vuoto e tutte le scritture sono ignorate.
/// - Nessun testo grezzo di notifica nei log o nello store.
actor MemoryService {
    static let shared = MemoryService(syncDefaultsSuite: MemoryScopeDefaults.appGroupSuite)

    private let directoryURL: URL
    private let accessMode: MemoryAccessMode
    private let limits: MemoryLimits
    private let syncDefaultsSuite: String?

    private var scope: String
    private var demoMode: Bool
    private var store: MemoryStore?

    init(
        directoryURL: URL? = nil,
        userId: String? = nil,
        scopeOverride: String? = nil,
        demoMode: Bool = false,
        accessMode: MemoryAccessMode = .readWrite,
        limits: MemoryLimits = MemoryLimits(),
        syncDefaultsSuite: String? = nil
    ) {
        self.directoryURL = directoryURL ?? MemoryStore.defaultDirectoryURL()
        self.accessMode = accessMode
        self.limits = limits
        self.syncDefaultsSuite = syncDefaultsSuite
        self.scope = scopeOverride ?? MemoryScope.scope(for: userId?.lowercased())
        self.demoMode = demoMode
        self.store = demoMode
            ? nil
            : MemoryStore(directoryURL: self.directoryURL, scope: self.scope, accessMode: accessMode, limits: limits)
    }

    static func readOnly(
        directoryURL: URL? = nil,
        userId: String? = nil,
        scopeOverride: String? = nil,
        demoMode: Bool = false,
        limits: MemoryLimits = MemoryLimits()
    ) -> MemoryService {
        MemoryService(
            directoryURL: directoryURL,
            userId: userId,
            scopeOverride: scopeOverride,
            demoMode: demoMode,
            accessMode: .readOnly,
            limits: limits,
            syncDefaultsSuite: nil
        )
    }

    /// Crea un lettore sola lettura allineato allo scope attivo salvato dall'app principale
    /// (usato dagli App Intent in processo separato, §29.1).
    static func readOnlyForActiveAppScope(
        directoryURL: URL? = nil,
        defaultsSuite: String? = MemoryScopeDefaults.appGroupSuite,
        limits: MemoryLimits = MemoryLimits()
    ) -> MemoryService {
        let ctx = MemoryScopeDefaults.load(suiteName: defaultsSuite)
        return MemoryService(
            directoryURL: directoryURL,
            scopeOverride: ctx.scope,
            demoMode: ctx.demoMode,
            accessMode: .readOnly,
            limits: limits,
            syncDefaultsSuite: nil
        )
    }

    // MARK: - Lifecycle, Account Isolation & Demo Mode (M07, M08, M10, M13, M14)

    func currentScope() -> String { scope }
    func isDemoMode() -> Bool { demoMode }
    func databaseURL() -> URL { directoryURL.appendingPathComponent(MemoryScope.fileName(for: scope)) }

    /// Contatore delle scritture fallite del file aperto (vedi `MemoryStore.failedTransactions`).
    func failedWriteCount() -> Int {
        store?.failedTransactions ?? 0
    }

    func storeStatus() -> MemoryStoreStatus {
        if demoMode { return .disabledDemo }
        return store?.status ?? .readOnlyUnavailable
    }

    func consumeCorruptionNotice() -> Bool {
        store?.consumeCorruptionNotice() ?? false
    }

    func configure(userId: String?, demoMode: Bool) {
        // Id in minuscolo come su Android (Supabase lo dà minuscolo, `UUID.uuidString` maiuscolo): stesso utente,
        // stesso scope su entrambe le piattaforme (§29.9).
        let nextScope = MemoryScope.scope(for: userId?.lowercased())
        let changed = (nextScope != scope) || (demoMode != self.demoMode)
        scope = nextScope
        self.demoMode = demoMode
        if let suite = syncDefaultsSuite {
            MemoryScopeDefaults.save(scope: scope, demoMode: demoMode, suiteName: suite)
        }
        guard changed else { return }
        reopenStore()
    }

    func switchAccount(userId: String?) {
        configure(userId: userId, demoMode: demoMode)
    }

    func setDemoMode(_ enabled: Bool) {
        guard enabled != demoMode else { return }
        demoMode = enabled
        if let suite = syncDefaultsSuite {
            MemoryScopeDefaults.save(scope: scope, demoMode: demoMode, suiteName: suite)
        }
        reopenStore()
    }

    func close() {
        store?.close()
        store = nil
    }

    /// «Dimentica tutto» (§29.6, M10): chiude, cancella e ricrea vuoto il file dell'account corrente.
    /// Non tocca la cassetta ne i movimenti SwiftData; lo storico S12 puo essere subito ricostruito.
    func forgetAll() {
        guard !demoMode, accessMode == .readWrite else { return }
        if store == nil {
            reopenStore()
        }
        store?.resetAndRecreateEmpty(markLegacySkipped: true)
    }

    private func reopenStore() {
        store?.close()
        if demoMode {
            store = nil
        } else {
            store = MemoryStore(directoryURL: directoryURL, scope: scope, accessMode: accessMode, limits: limits)
        }
    }

    private var writableStore: MemoryStore? {
        guard !demoMode, let store else { return nil }
        guard store.isWritable else {
            store.recordUnavailableWrite()
            return nil
        }
        return store
    }

    private var readableStore: MemoryStore? {
        guard !demoMode, let store, store.isOpen else { return nil }
        return store
    }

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

    // MARK: - Strato 4 Transfer Pairing Memory APIs (S8, S9, S10, S12, §28, S-83g1)

    /// S8 · Registra un nome del titolare (`selfName`) per riconoscere i bonifici verso sé stessi (§28.3, T01).
    @discardableResult
    func recordSelfName(
        _ name: String,
        eventId: String,
        at: Int64,
        origin: String = "user"
    ) -> Bool {
        let key = MemoryScope.normalizedKey(name)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !isSensitive(trimmed) else { return false }
        return applyExplicitCorrection(
            fromKind: .selfIdentity, fromKey: "owner", fromScope: "", fromLabel: nil,
            toKind: .selfIdentity, toKey: key, toScope: "name", toLabel: trimmed,
            rel: .selfRelation, context: "",
            eventId: eventId, at: at, origin: origin,
            demoteSiblings: false, payload: nil
        )
    }

    func loadSelfNames() -> Set<String> {
        guard let store = readableStore else { return [] }
        do {
            let rows = try store.query(
                """
                SELECT tn.key
                FROM edge e
                JOIN node fn ON fn.id = e.from_id
                JOIN node tn ON tn.id = e.to_id
                WHERE fn.kind = ? AND tn.kind = ? AND e.rel = ? AND e.state NOT IN ('revoked', 'suspended', 'void');
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryNodeKind.selfIdentity.rawValue)
                    MemoryStore.bindText(stmt, 2, MemoryNodeKind.selfIdentity.rawValue)
                    MemoryStore.bindText(stmt, 3, MemoryRelation.selfRelation.rawValue)
                },
                map: { stmt in MemoryStore.columnText(stmt, 0) ?? "" }
            )
            return Set(rows.filter { !$0.isEmpty })
        } catch {
            return []
        }
    }

    /// S10 · Registra alias controparte -> persona delle spese divise (§28.3, T04).
    @discardableResult
    func recordPersonAlias(
        counterpartyKey: String,
        personId: String,
        personLabel: String? = nil,
        eventId: String,
        at: Int64,
        origin: String = "user"
    ) -> Bool {
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        guard !cp.isEmpty, !personId.isEmpty, !isSensitive(cp), !isSensitive(personLabel) else { return false }
        return applyExplicitCorrection(
            fromKind: .counterparty, fromKey: cp, fromScope: "", fromLabel: nil,
            toKind: .person, toKey: personId, toScope: "", toLabel: personLabel,
            rel: .aliasOfPerson, context: "",
            eventId: eventId, at: at, origin: origin,
            demoteSiblings: false, payload: nil
        )
    }

    /// S10 targets for one counterparty. Keep ambiguous aliases visible to the caller.
    func personAliasTargets(counterpartyKey: String) -> Set<String> {
        guard let store = readableStore,
              let id = try? findNodeId(store, kind: .counterparty, key: MemoryScope.normalizedKey(counterpartyKey), scope: ""),
              let rows = try? queryEdgeCandidates(store, fromId: id, rel: .aliasOfPerson, context: "") else { return [] }
        return Set(rows.filter { $0.state != .revoked && $0.state != .suspended && $0.state != .void }.map(\.targetKey))
    }

    func loadPersonAliases() -> Set<String> {
        guard let store = readableStore else { return [] }
        do {
            let rows = try store.query(
                """
                SELECT fn.key
                FROM edge e
                JOIN node fn ON fn.id = e.from_id
                JOIN node tn ON tn.id = e.to_id
                WHERE fn.kind = ? AND tn.kind = ? AND e.rel = ? AND e.state NOT IN ('revoked', 'suspended', 'void');
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryNodeKind.counterparty.rawValue)
                    MemoryStore.bindText(stmt, 2, MemoryNodeKind.person.rawValue)
                    MemoryStore.bindText(stmt, 3, MemoryRelation.aliasOfPerson.rawValue)
                },
                map: { stmt in MemoryStore.columnText(stmt, 0) ?? "" }
            )
            return Set(rows.filter { !$0.isEmpty })
        } catch {
            return []
        }
    }

    /// S9 · Carica tutte le coppie di trasferimento attive A -> B (+ controparte) (§28.3, §28.6, T16).
    func loadTransferPairs() -> [MemoryTransferPairRecord] {
        guard let store = readableStore else { return [] }
        do {
            let rows = try store.query(
                """
                SELECT fn.key, tn.key, e.context, e.state, e.confirmations, e.last_at
                FROM edge e
                JOIN node fn ON fn.id = e.from_id
                JOIN node tn ON tn.id = e.to_id
                WHERE fn.kind = ? AND tn.kind = ? AND e.rel = ? AND e.state NOT IN ('revoked', 'suspended', 'void')
                ORDER BY e.last_at DESC, e.confirmations DESC;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryNodeKind.ledgerAccount.rawValue)
                    MemoryStore.bindText(stmt, 2, MemoryNodeKind.ledgerAccount.rawValue)
                    MemoryStore.bindText(stmt, 3, MemoryRelation.transferPair.rawValue)
                },
                map: { stmt in
                    let ctx = MemoryStore.columnText(stmt, 2) ?? ""
                    let cp = ctx.hasPrefix("cp=") ? String(ctx.dropFirst(3)) : ""
                    let stateStr = MemoryStore.columnText(stmt, 3) ?? ""
                    return MemoryTransferPairRecord(
                        debitAccountId: MemoryStore.columnText(stmt, 0) ?? "",
                        creditAccountId: MemoryStore.columnText(stmt, 1) ?? "",
                        counterpartyKey: cp,
                        state: MemoryEdgeState(rawValue: stateStr) ?? .observed,
                        confirmations: Int(sqlite3_column_int(stmt, 4)),
                        lastAtEpochSeconds: sqlite3_column_int64(stmt, 5)
                    )
                }
            )
            return rows.filter { !$0.debitAccountId.isEmpty && !$0.creditAccountId.isEmpty && $0.debitAccountId != $0.creditAccountId }
        } catch {
            return []
        }
    }

    /// S12 · Controparti con storico di spese/entrate normali (indizio contrario §28.3).
    func loadNormalHistoryCounterparties() -> Set<String> {
        guard let store = readableStore else { return [] }
        do {
            let rows = try store.query(
                "SELECT DISTINCT counterparty_key FROM history_index WHERE count > 0;",
                map: { stmt in MemoryStore.columnText(stmt, 0) ?? "" }
            )
            return Set(rows.filter { !$0.isEmpty })
        } catch {
            return []
        }
    }

    // MARK: - Strato 3 Association & Wallet APIs (§27, S-83w1)

    /// Carica tutti gli archi identificativo -> conto con stato, conferme e contraddizioni reali (§27).
    func loadAssociationEdges() -> [BankAssociationEdge] {
        guard let store = readableStore else { return [] }
        do {
            let rows = try store.query(
                """
                SELECT fn.scope, fn.key, fn.label, tn.key, e.state, e.confirmations, e.contradictions, e.last_at, e.payload
                FROM edge e
                JOIN node fn ON fn.id = e.from_id
                JOIN node tn ON tn.id = e.to_id
                WHERE fn.kind = ? AND tn.kind = ? AND e.rel = ? AND e.state NOT IN ('revoked', 'void')
                ORDER BY e.id ASC;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryNodeKind.identifier.rawValue)
                    MemoryStore.bindText(stmt, 2, MemoryNodeKind.ledgerAccount.rawValue)
                    MemoryStore.bindText(stmt, 3, MemoryRelation.usesAccount.rawValue)
                },
                map: { stmt in
                    (
                        source: MemoryStore.columnText(stmt, 0) ?? "",
                        idKey: MemoryStore.columnText(stmt, 1) ?? "",
                        nodeLabel: MemoryStore.columnText(stmt, 2),
                        accountStr: MemoryStore.columnText(stmt, 3) ?? "",
                        stateStr: MemoryStore.columnText(stmt, 4) ?? "",
                        confirmations: Int(sqlite3_column_int(stmt, 5)),
                        contradictions: Int(sqlite3_column_int(stmt, 6)),
                        lastAt: sqlite3_column_int64(stmt, 7),
                        payloadJson: MemoryStore.columnText(stmt, 8)
                    )
                }
            )
            return rows.compactMap { row -> BankAssociationEdge? in
                guard let accountId = UUID(uuidString: row.accountStr),
                      let (memKind, suffix) = parseIdentifierKey(row.idKey),
                      let bankKind = memKind.bankAccountIdentifierKind else { return nil }
                let payload = MemoryEdgePayload.decode(row.payloadJson)
                let state = MemoryEdgeState(rawValue: row.stateStr) ?? .observed
                let enabled = payload.enabled ?? (state != .suspended)
                let linkId = payload.linkId.flatMap(UUID.init(uuidString:))
                let label = payload.label ?? row.nodeLabel
                let sourceId = payload.sourceId ?? row.source
                return BankAssociationEdge(
                    sourceId: BankAccountDirectory.sourceKey(sourceId),
                    kind: bankKind,
                    suffix: suffix,
                    accountId: accountId,
                    state: state,
                    enabled: enabled,
                    confirmations: row.confirmations,
                    contradictions: row.contradictions,
                    lastAtEpochSeconds: row.lastAt,
                    linkId: linkId,
                    label: label?.isEmpty == true ? nil : label
                )
            }
        } catch {
            return []
        }
    }

    /// Stato attuale (incluso `revoked` e `suspended`) di un collegamento identificativo -> conto.
    func accountLinkState(
        sourceKey: String,
        kind: MemoryIdentifierKind,
        suffix: String,
        accountId: String
    ) -> MemoryEdgeState? {
        guard let store = readableStore else { return nil }
        let src = MemoryScope.normalizedKey(sourceKey)
        let idKey = MemoryScope.identifierNodeKey(kind: kind, suffix: suffix)
        let context = "source=\(src)"
        do {
            guard let fromId = try findNodeId(store, kind: .identifier, key: idKey, scope: src),
                  let toId = try findNodeId(store, kind: .ledgerAccount, key: accountId, scope: ""),
                  let edge = try findEdge(store, fromId: fromId, rel: .usesAccount, context: context, toId: toId) else {
                return nil
            }
            return edge.state == .void ? nil : edge.state
        } catch {
            return nil
        }
    }

    /// Verifica un identificativo verso `accountId` e revoca gli eventuali archi `suspended` verso altri conti (§27.2.8, A12).
    @discardableResult
    func verifyAccountAndRevokeSuspended(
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
        let verified = correctAccount(
            sourceKey: sourceKey,
            kind: kind,
            suffix: suffix,
            accountId: accountId,
            eventId: eventId,
            at: at,
            label: label,
            linkId: linkId,
            origin: origin
        )
        guard verified, let store = writableStore else { return verified }
        let src = MemoryScope.normalizedKey(sourceKey)
        let idKey = MemoryScope.identifierNodeKey(kind: kind, suffix: suffix)
        let context = "source=\(src)"
        do {
            try store.inTransaction {
                guard let fromId = try findNodeId(store, kind: .identifier, key: idKey, scope: src) else { return }
                let suspendedOthers = try store.query(
                    """
                    SELECT e.id, tn.key
                    FROM edge e
                    JOIN node tn ON tn.id = e.to_id
                    WHERE e.from_id = ? AND e.rel = ? AND e.context = ? AND e.state = ?;
                    """,
                    bind: { stmt in
                        sqlite3_bind_int64(stmt, 1, fromId)
                        MemoryStore.bindText(stmt, 2, MemoryRelation.usesAccount.rawValue)
                        MemoryStore.bindText(stmt, 3, context)
                        MemoryStore.bindText(stmt, 4, MemoryEdgeState.suspended.rawValue)
                    },
                    map: { stmt in
                        (sqlite3_column_int64(stmt, 0), MemoryStore.columnText(stmt, 1) ?? "")
                    }
                )
                for (edgeId, targetId) in suspendedOthers where targetId.caseInsensitiveCompare(accountId) != .orderedSame {
                    let revokeEvent = "\(eventId)|revoke|\(targetId)"
                    if !(try evidenceExists(store, edgeId: edgeId, eventId: revokeEvent)) {
                        try insertEvidence(store, edgeId: edgeId, eventId: revokeEvent, kind: .revoke, at: at)
                        try store.step(
                            "UPDATE edge SET state = ?, last_at = MAX(last_at, ?), revision = revision + 1 WHERE id = ?;",
                            bind: { stmt in
                                MemoryStore.bindText(stmt, 1, MemoryEdgeState.revoked.rawValue)
                                sqlite3_bind_int64(stmt, 2, at)
                                sqlite3_bind_int64(stmt, 3, edgeId)
                            }
                        )
                        try store.compactEvidencesIfNeeded(edgeId: edgeId)
                    }
                }
            }
        } catch {
            // La verifica principale resta salvata.
        }
        return true
    }

    /// Aggiunge un conto allo `scope(source)` tramite «Collega questo conto a <fonte>» (§27.1, §27.2.5, A07, A11).
    @discardableResult
    func recordSourceScope(
        sourceKey: String,
        accountId: String,
        eventId: String,
        at: Int64,
        origin: String = "scope"
    ) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        guard !src.isEmpty, !accountId.isEmpty, !isSensitive(src) else { return false }
        return applyExplicitCorrection(
            fromKind: .source, fromKey: src, fromScope: "", fromLabel: nil,
            toKind: .ledgerAccount, toKey: accountId, toScope: "", toLabel: nil,
            rel: .usesAccount, context: "scope",
            eventId: eventId, at: at, origin: origin,
            demoteSiblings: false, payload: nil
        )
    }

    func loadAllSourceScopes() -> [String: Set<String>] {
        guard let store = readableStore else { return [:] }
        do {
            let rows = try store.query(
                """
                SELECT fn.key, tn.key
                FROM edge e
                JOIN node fn ON fn.id = e.from_id
                JOIN node tn ON tn.id = e.to_id
                WHERE fn.kind = ? AND tn.kind = ? AND e.rel = ? AND e.context = 'scope' AND e.state = ?;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryNodeKind.source.rawValue)
                    MemoryStore.bindText(stmt, 2, MemoryNodeKind.ledgerAccount.rawValue)
                    MemoryStore.bindText(stmt, 3, MemoryRelation.usesAccount.rawValue)
                    MemoryStore.bindText(stmt, 4, MemoryEdgeState.verified.rawValue)
                },
                map: { stmt in
                    (MemoryStore.columnText(stmt, 0) ?? "", MemoryStore.columnText(stmt, 1) ?? "")
                }
            )
            var result: [String: Set<String>] = [:]
            for (src, acc) in rows where !src.isEmpty && !acc.isEmpty {
                result[src, default: []].insert(acc)
            }
            return result
        } catch {
            return [:]
        }
    }

    /// Registra la conferma d'uso fonte -> conto (senza identificativo) per consolidamento e ordine (§27.5, A01-A03).
    @discardableResult
    func confirmSourceUsage(
        sourceKey: String,
        accountId: String,
        eventId: String,
        at: Int64,
        origin: String = "confirm"
    ) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        guard !src.isEmpty, !accountId.isEmpty, !isSensitive(src) else { return false }
        return applyConfirmation(
            fromKind: .source, fromKey: src, fromScope: "", fromLabel: nil,
            toKind: .ledgerAccount, toKey: accountId, toScope: "", toLabel: nil,
            rel: .usesAccount, context: "usage",
            eventId: eventId, at: at, origin: origin, payload: nil
        )
    }

    /// Registra una correzione su un conto «probabile» unico per fonte (§33: se > 1 su 10 smette di preselezionare).
    @discardableResult
    func contradictSourceUsage(
        sourceKey: String,
        expectedAccountId: String,
        eventId: String,
        at: Int64
    ) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        guard !src.isEmpty, !expectedAccountId.isEmpty, !isSensitive(src), let store = writableStore else { return false }
        do {
            return try store.inTransaction {
                let fromId = try upsertNode(store, kind: .source, key: src, scope: "", label: nil, at: at)
                let toId = try upsertNode(store, kind: .ledgerAccount, key: expectedAccountId, scope: "", label: nil, at: at)
                if let existing = try findEdge(store, fromId: fromId, rel: .usesAccount, context: "usage", toId: toId) {
                    if try evidenceExists(store, edgeId: existing.id, eventId: eventId) { return false }
                    try insertEvidence(store, edgeId: existing.id, eventId: eventId, kind: .contradict, at: at)
                    try store.step(
                        """
                        UPDATE edge
                        SET contradictions = contradictions + 1, last_at = MAX(last_at, ?), revision = revision + 1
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
                let edgeId = try insertEdge(
                    store, fromId: fromId, toId: toId, rel: .usesAccount, context: "usage",
                    state: .observed, confirmations: 0, corrections: 0, contradictions: 1,
                    firstAt: at, lastAt: at, origin: "contradict", payload: nil
                )
                try insertEvidence(store, edgeId: edgeId, eventId: eventId, kind: .contradict, at: at)
                try pruneIfNeeded(store)
                return true
            }
        } catch {
            return false
        }
    }

    func loadAllSourceUsage() -> [String: [BankSourceUsageEdge]] {
        guard let store = readableStore else { return [:] }
        do {
            let rows = try store.query(
                """
                SELECT fn.key, tn.key, e.confirmations, e.contradictions, e.last_at
                FROM edge e
                JOIN node fn ON fn.id = e.from_id
                JOIN node tn ON tn.id = e.to_id
                WHERE fn.kind = ? AND tn.kind = ? AND e.rel = ? AND e.context = 'usage' AND e.state NOT IN ('revoked', 'void');
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryNodeKind.source.rawValue)
                    MemoryStore.bindText(stmt, 2, MemoryNodeKind.ledgerAccount.rawValue)
                    MemoryStore.bindText(stmt, 3, MemoryRelation.usesAccount.rawValue)
                },
                map: { stmt in
                    (
                        source: MemoryStore.columnText(stmt, 0) ?? "",
                        accountStr: MemoryStore.columnText(stmt, 1) ?? "",
                        confirmations: Int(sqlite3_column_int(stmt, 2)),
                        contradictions: Int(sqlite3_column_int(stmt, 3)),
                        lastAt: sqlite3_column_int64(stmt, 4)
                    )
                }
            )
            var result: [String: [BankSourceUsageEdge]] = [:]
            for row in rows {
                guard !row.source.isEmpty, let accountId = UUID(uuidString: row.accountStr) else { continue }
                result[row.source, default: []].append(BankSourceUsageEdge(
                    sourceId: row.source,
                    accountId: accountId,
                    confirmations: row.confirmations,
                    contradictions: row.contradictions,
                    lastAtEpochSeconds: row.lastAt
                ))
            }
            return result
        } catch {
            return [:]
        }
    }

    /// Interruttore «Pagamenti col telefono (Wallet)» in Conti (§27.4, W01).
    /// Acceso: per ogni carta `verified` del conto crea un `walletCard` `assumed`; se l'utente inserisce
    /// `customLast4`, lo salva come `walletCard` `verified`. Spento: revoca i `walletCard` del conto.
    @discardableResult
    func setWalletEnabled(
        accountId: String,
        enabled: Bool,
        walletSourceKey: String = "wallet",
        cardSuffixes: [String],
        customLast4: String? = nil,
        eventId: String,
        at: Int64
    ) -> Bool {
        let src = MemoryScope.normalizedKey(walletSourceKey)
        guard !src.isEmpty, !accountId.isEmpty else { return false }
        if !enabled {
            guard let store = writableStore else { return false }
            do {
                return try store.inTransaction {
                    let rows = try store.query(
                        """
                        SELECT e.id, fn.key
                        FROM edge e
                        JOIN node fn ON fn.id = e.from_id
                        JOIN node tn ON tn.id = e.to_id
                        WHERE fn.kind = ? AND fn.scope = ? AND tn.kind = ? AND tn.key = ?
                          AND e.rel = ? AND e.state NOT IN ('revoked', 'void');
                        """,
                        bind: { stmt in
                            MemoryStore.bindText(stmt, 1, MemoryNodeKind.identifier.rawValue)
                            MemoryStore.bindText(stmt, 2, src)
                            MemoryStore.bindText(stmt, 3, MemoryNodeKind.ledgerAccount.rawValue)
                            MemoryStore.bindText(stmt, 4, accountId)
                            MemoryStore.bindText(stmt, 5, MemoryRelation.usesAccount.rawValue)
                        },
                        map: { stmt in
                            (sqlite3_column_int64(stmt, 0), MemoryStore.columnText(stmt, 1) ?? "")
                        }
                    )
                    for (edgeId, idKey) in rows {
                        guard let (kind, _) = parseIdentifierKey(idKey), kind == .walletCard else { continue }
                        let ev = "\(eventId)|wallet-off|\(edgeId)"
                        if !(try evidenceExists(store, edgeId: edgeId, eventId: ev)) {
                            try insertEvidence(store, edgeId: edgeId, eventId: ev, kind: .revoke, at: at)
                            try store.step(
                                "UPDATE edge SET state = ?, last_at = MAX(last_at, ?), revision = revision + 1 WHERE id = ?;",
                                bind: { stmt in
                                    MemoryStore.bindText(stmt, 1, MemoryEdgeState.revoked.rawValue)
                                    sqlite3_bind_int64(stmt, 2, at)
                                    sqlite3_bind_int64(stmt, 3, edgeId)
                                }
                            )
                            try store.compactEvidencesIfNeeded(edgeId: edgeId)
                        }
                    }
                    return true
                }
            } catch {
                return false
            }
        }

        var ok = true
        for raw in cardSuffixes {
            guard let suffix = BankAccountIdentifierKind.walletCard.normalizedSuffix(raw) else { continue }
            // Se era stato revocato dallo spegnimento dell'interruttore Wallet, riattiva come `assumed`.
            _ = recordOrRestoreAssumedWalletCard(
                sourceKey: src, suffix: suffix, accountId: accountId,
                eventId: "\(eventId)|assumed|\(suffix)", at: at
            )
        }
        if let customRaw = customLast4,
           let customSuffix = BankAccountIdentifierKind.walletCard.normalizedSuffix(customRaw) {
            ok = verifyAccountAndRevokeSuspended(
                sourceKey: src,
                kind: .walletCard,
                suffix: customSuffix,
                accountId: accountId,
                eventId: "\(eventId)|custom|\(customSuffix)",
                at: at,
                origin: "wallet_manual"
            ) && ok
        }
        return ok
    }

    private func recordOrRestoreAssumedWalletCard(
        sourceKey: String,
        suffix: String,
        accountId: String,
        eventId: String,
        at: Int64
    ) -> Bool {
        let src = MemoryScope.normalizedKey(sourceKey)
        let idKey = MemoryScope.identifierNodeKey(kind: .walletCard, suffix: suffix)
        guard !src.isEmpty, !accountId.isEmpty, let store = writableStore else { return false }
        let context = "source=\(src)"
        var payload = MemoryEdgePayload()
        payload.enabled = true
        payload.identifierKind = MemoryIdentifierKind.walletCard.rawValue
        payload.identifierSuffix = suffix
        payload.sourceId = src

        do {
            return try store.inTransaction {
                let fromId = try upsertNode(store, kind: .identifier, key: idKey, scope: src, label: nil, at: at)
                let toId = try upsertNode(store, kind: .ledgerAccount, key: accountId, scope: "", label: nil, at: at)
                if let existing = try findEdge(store, fromId: fromId, rel: .usesAccount, context: context, toId: toId) {
                    if existing.state == .verified { return true }
                    if try evidenceExists(store, edgeId: existing.id, eventId: eventId) { return false }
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
                    firstAt: at, lastAt: at, origin: "wallet", payload: payload
                )
                try insertEvidence(store, edgeId: edgeId, eventId: eventId, kind: .confirm, at: at)
                try pruneIfNeeded(store)
                return true
            }
        } catch {
            return false
        }
    }

    /// Promuove automaticamente un `walletCard` `assumed` verso `accountId` a `verified` quando abbinato
    /// a una bozza banca già verificata sullo stesso conto (§27.4, W03).
    @discardableResult
    func promoteAssumedWalletCard(
        walletSourceKey: String,
        suffix: String,
        accountId: String,
        eventId: String,
        at: Int64
    ) -> Bool {
        let state = accountLinkState(sourceKey: walletSourceKey, kind: .walletCard, suffix: suffix, accountId: accountId)
        guard state == .assumed else { return false }
        return verifyAccountAndRevokeSuspended(
            sourceKey: walletSourceKey,
            kind: .walletCard,
            suffix: suffix,
            accountId: accountId,
            eventId: eventId,
            at: at,
            origin: "wallet_pair_verified"
        )
    }

    // MARK: - BankAccountLink Adapter (§29.8)

    func loadAccountLinks() -> [BankAccountLink] {
        guard let store = readableStore else { return [] }
        do {
            let rows = try store.query(
                """
                SELECT fn.scope, fn.key, fn.label, tn.key, e.state, e.last_at, e.payload
                FROM edge e
                JOIN node fn ON fn.id = e.from_id
                JOIN node tn ON tn.id = e.to_id
                WHERE fn.kind = ? AND tn.kind = ? AND e.rel = ? AND e.state NOT IN ('revoked', 'void')
                ORDER BY e.id ASC;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, MemoryNodeKind.identifier.rawValue)
                    MemoryStore.bindText(stmt, 2, MemoryNodeKind.ledgerAccount.rawValue)
                    MemoryStore.bindText(stmt, 3, MemoryRelation.usesAccount.rawValue)
                },
                map: { stmt in
                    (
                        source: MemoryStore.columnText(stmt, 0) ?? "",
                        idKey: MemoryStore.columnText(stmt, 1) ?? "",
                        nodeLabel: MemoryStore.columnText(stmt, 2),
                        accountStr: MemoryStore.columnText(stmt, 3) ?? "",
                        stateStr: MemoryStore.columnText(stmt, 4) ?? "",
                        lastAt: sqlite3_column_int64(stmt, 5),
                        payloadJson: MemoryStore.columnText(stmt, 6)
                    )
                }
            )
            return rows.compactMap { row -> BankAccountLink? in
                guard let accountId = UUID(uuidString: row.accountStr),
                      let (kind, suffix) = parseIdentifierKey(row.idKey),
                      let bankKind = kind.bankAccountIdentifierKind else { return nil }
                let payload = MemoryEdgePayload.decode(row.payloadJson)
                let linkId = payload.linkId.flatMap(UUID.init(uuidString:))
                    ?? BankTransferDraft.stableID("memory-account-link|\(row.source)|\(row.idKey)|\(accountId.uuidString)")
                let state = MemoryEdgeState(rawValue: row.stateStr) ?? .observed
                let enabled = payload.enabled ?? (state != .suspended)
                let verified: Bool = {
                    if state == .verified { return true }
                    if state == .suspended { return payload.wasVerified ?? false }
                    return false
                }()
                let label = payload.label ?? row.nodeLabel
                let sourceId = payload.sourceId ?? row.source
                return BankAccountLink(
                    id: linkId,
                    sourceId: sourceId,
                    kind: bankKind,
                    suffix: suffix,
                    accountId: accountId,
                    label: label?.isEmpty == true ? nil : label,
                    verified: verified,
                    enabled: enabled,
                    updatedAtEpochSeconds: row.lastAt
                )
            }
        } catch {
            return []
        }
    }

    @discardableResult
    func replaceAccountLinks(_ links: [BankAccountLink], now: Int64) -> Bool {
        guard let store = writableStore else { return false }
        do {
            return try store.inTransaction {
                // Aggiornamento per differenza (§29.5): gli archi presenti in `links` restano (contatori ed evidenze
                // intatti), si cancellano solo quelli dei tipi gestiti che non compaiono più, e solo dopo che tutti
                // i collegamenti nuovi sono stati scritti.
                var kept = Set<Int64>()
                for link in links {
                    if let edgeId = try upsertBankAccountLinkInTransaction(store, link: link, now: now, origin: "user") {
                        kept.insert(edgeId)
                    }
                }
                let existing = try store.query(
                    """
                    SELECT e.id, fn.key
                    FROM edge e
                    JOIN node fn ON fn.id = e.from_id
                    WHERE fn.kind = ? AND e.rel = ? AND e.state NOT IN ('revoked', 'void');
                    """,
                    bind: { stmt in
                        MemoryStore.bindText(stmt, 1, MemoryNodeKind.identifier.rawValue)
                        MemoryStore.bindText(stmt, 2, MemoryRelation.usesAccount.rawValue)
                    },
                    map: { stmt in
                        (sqlite3_column_int64(stmt, 0), MemoryStore.columnText(stmt, 1) ?? "")
                    }
                )
                for (edgeId, idKey) in existing where !kept.contains(edgeId) {
                    if let (kind, _) = parseIdentifierKey(idKey), kind.bankAccountIdentifierKind != nil {
                        try store.step("DELETE FROM edge WHERE id = ?;") { stmt in
                            sqlite3_bind_int64(stmt, 1, edgeId)
                        }
                    }
                }
                try pruneIfNeeded(store)
                return true
            }
        } catch {
            return false
        }
    }

    // MARK: - Legacy One-Time Import (§29.8, M12)

    func hasCompletedLegacyImport() -> Bool {
        guard let store = readableStore else { return false }
        return store.getMeta("legacy_import_v1") != nil
    }

    /// Import una tantum non distruttivo: legge i vecchi dati in memoria e li importa in SQLite.
    /// I file JSON legacy su disco non vengono mai modificati ne cancellati (§29.8, M12).
    @discardableResult
    func importLegacyIfNeeded(_ legacy: MemoryLegacySnapshot) -> Bool {
        guard let store = writableStore else { return false }
        guard store.getMeta("legacy_import_v1") == nil else { return false }

        do {
            return try store.inTransaction {
                // 1. Account links (da bank-account-links-v1.json, oppure fallback legacy cardLinks)
                let linksToImport: [BankAccountLink] = {
                    if !legacy.accountLinks.isEmpty { return legacy.accountLinks }
                    return legacy.legacyCardLinks.compactMap { old in
                        guard let account = UUID(uuidString: old.accountId),
                              let rawSuffix = old.last4,
                              let suffix = BankAccountIdentifierKind.card.normalizedSuffix(rawSuffix),
                              BankAccountDirectory.isConcreteSource(old.sourceId) else { return nil }
                        let src = BankAccountDirectory.sourceKey(old.sourceId)
                        let key = "\(src)|\(suffix)|\(account.uuidString)"
                        return BankAccountLink(
                            id: BankTransferDraft.stableID("legacy-account-link|" + key),
                            sourceId: src,
                            kind: .card,
                            suffix: suffix,
                            accountId: account,
                            label: nil,
                            verified: false,
                            enabled: true,
                            updatedAtEpochSeconds: 0
                        )
                    }
                }()

                for link in linksToImport {
                    _ = try upsertBankAccountLinkInTransaction(store, link: link, now: legacy.importedAt, origin: "legacy")
                }

                // 2. merchantMemory -> S3 (titled) + S4 (categorized)
                for rule in legacy.merchantMemory {
                    let cp = MemoryScope.normalizedKey(rule.merchantKey)
                    let customName = rule.customName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cp.isEmpty, !isSensitive(cp) else { continue }
                    let eventId = "legacy|merchant|\(cp)"
                    let at = rule.updatedAtEpochSeconds > 0 ? rule.updatedAtEpochSeconds : legacy.importedAt

                    if !customName.isEmpty, !isSensitive(customName) {
                        let titleKey = MemoryScope.normalizedKey(customName)
                        if !titleKey.isEmpty {
                            let fromId = try upsertNode(store, kind: .counterparty, key: cp, scope: "", label: nil, at: at)
                            let toId = try upsertNode(store, kind: .phrase, key: titleKey, scope: "title", label: customName, at: at)
                            if try findEdge(store, fromId: fromId, rel: .titled, context: "", toId: toId) == nil {
                                let edgeId = try insertEdge(
                                    store, fromId: fromId, toId: toId, rel: .titled, context: "",
                                    state: .verified, confirmations: 0, corrections: 1, contradictions: 0,
                                    firstAt: at, lastAt: at, origin: "legacy", payload: nil
                                )
                                try insertEvidence(store, edgeId: edgeId, eventId: eventId, kind: .legacy, at: at)
                            }
                        }
                    }

                    if let cat = rule.categoryName?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !cat.isEmpty, !isSensitive(cat) {
                        let fromId = try upsertNode(store, kind: .counterparty, key: cp, scope: "", label: nil, at: at)
                        let toId = try upsertNode(store, kind: .category, key: cat, scope: "", label: cat, at: at)
                        let context = "dir=\(BankMovementDirection.out.rawValue)"
                        if try findEdge(store, fromId: fromId, rel: .categorized, context: context, toId: toId) == nil {
                            let edgeId = try insertEdge(
                                store, fromId: fromId, toId: toId, rel: .categorized, context: context,
                                state: .verified, confirmations: 0, corrections: 1, contradictions: 0,
                                firstAt: at, lastAt: at, origin: "legacy", payload: nil
                            )
                            try insertEvidence(store, edgeId: edgeId, eventId: eventId, kind: .legacy, at: at)
                        }
                    }
                }

                // 3. userRules -> S4 per fonte/parola
                for rule in legacy.userRules {
                    guard let cat = rule.categoryName?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !cat.isEmpty, !isSensitive(cat) else { continue }
                    let keyword = MemoryScope.normalizedKey(rule.containsKeyword)
                    let src = MemoryScope.normalizedKey(rule.sourceId)
                    guard !keyword.isEmpty, !isSensitive(keyword), !isSensitive(src) else { continue }
                    let dir = rule.direction == .unknown ? BankMovementDirection.out.rawValue : rule.direction.rawValue
                    let context = src.isEmpty ? "dir=\(dir)" : "source=\(src)|dir=\(dir)"
                    let eventId = "legacy|user-rule|\(rule.id)"
                    let fromId = try upsertNode(store, kind: .phrase, key: keyword, scope: src, label: nil, at: legacy.importedAt)
                    let toId = try upsertNode(store, kind: .category, key: cat, scope: "", label: cat, at: legacy.importedAt)
                    if try findEdge(store, fromId: fromId, rel: .categorized, context: context, toId: toId) == nil {
                        let edgeId = try insertEdge(
                            store, fromId: fromId, toId: toId, rel: .categorized, context: context,
                            state: .verified, confirmations: 0, corrections: 1, contradictions: 0,
                            firstAt: legacy.importedAt, lastAt: legacy.importedAt, origin: "legacy", payload: nil
                        )
                        try insertEvidence(store, edgeId: edgeId, eventId: eventId, kind: .legacy, at: legacy.importedAt)
                    }
                }

                try store.setMeta("legacy_import_v1", value: String(legacy.importedAt))
                try pruneIfNeeded(store)
                return true
            }
        } catch {
            return false
        }
    }

    // MARK: - S12 Rebuildable History Index (§29.7, M10, M18, M22)

    /// Ricostruisce l'indice S12 dai movimenti reali completati (non trasferimenti, non pianificati, non «E se»).
    /// Non crea mai archi o evidenze esplicite (M18). Eseguito fuori dal main thread sull'actor.
    @discardableResult
    func rebuildHistoryIndex(
        entries: [MemoryHistoryEntry],
        fingerprint: String? = nil,
        force: Bool = false
    ) -> Bool {
        guard let store = writableStore else { return false }
        if !force, let fingerprint, !fingerprint.isEmpty, store.getMeta("history_fingerprint") == fingerprint {
            return false
        }

        struct GroupKey: Hashable {
            let counterpartyKey: String
            let direction: String
            let categoryId: String
            let accountId: String
        }
        struct GroupStats {
            var count: Int = 0
            var lastAt: Int64 = 0
            var amountFrequency: [Int64: (count: Int, lastAt: Int64)] = [:]
        }

        var grouped: [GroupKey: GroupStats] = [:]
        grouped.reserveCapacity(min(entries.count, 4096))

        for entry in entries {
            guard entry.isDone, !entry.isTransfer, entry.direction != .unknown else { continue }
            let cp = MemoryScope.normalizedKey(entry.counterpartyKey)
            guard !cp.isEmpty, !isSensitive(cp) else { continue }
            let key = GroupKey(
                counterpartyKey: cp,
                direction: entry.direction.rawValue,
                categoryId: entry.categoryId.trimmingCharacters(in: .whitespacesAndNewlines),
                accountId: entry.accountId.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            var stats = grouped[key] ?? GroupStats()
            stats.count += 1
            if entry.at > stats.lastAt { stats.lastAt = entry.at }
            if entry.amountCents > 0 {
                let prev = stats.amountFrequency[entry.amountCents] ?? (0, 0)
                stats.amountFrequency[entry.amountCents] = (prev.count + 1, max(prev.lastAt, entry.at))
            }
            grouped[key] = stats
        }

        do {
            return try store.inTransaction {
                try store.execute("DELETE FROM history_index;")
                for (key, stats) in grouped {
                    let modeCents: Int64? = stats.amountFrequency.max { a, b in
                        if a.value.count != b.value.count { return a.value.count < b.value.count }
                        if a.value.lastAt != b.value.lastAt { return a.value.lastAt < b.value.lastAt }
                        return a.key > b.key
                    }?.key

                    try store.step(
                        """
                        INSERT INTO history_index(counterparty_key, direction, category_id, account_id, count, last_at, amount_mode_cents)
                        VALUES(?, ?, ?, ?, ?, ?, ?);
                        """,
                        bind: { stmt in
                            MemoryStore.bindText(stmt, 1, key.counterpartyKey)
                            MemoryStore.bindText(stmt, 2, key.direction)
                            MemoryStore.bindText(stmt, 3, key.categoryId)
                            MemoryStore.bindText(stmt, 4, key.accountId)
                            sqlite3_bind_int(stmt, 5, Int32(stats.count))
                            sqlite3_bind_int64(stmt, 6, stats.lastAt)
                            MemoryStore.bindInt64(stmt, 7, modeCents)
                        }
                    )
                }
                if let fingerprint {
                    try store.setMeta("history_fingerprint", value: fingerprint)
                }
                return true
            }
        } catch {
            return false
        }
    }

    func historySummaries(counterpartyKey: String, direction: BankMovementDirection) -> [MemoryHistorySummary] {
        guard let store = readableStore, direction != .unknown else { return [] }
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        guard !cp.isEmpty else { return [] }
        do {
            return try store.query(
                """
                SELECT counterparty_key, direction, category_id, account_id, count, last_at, amount_mode_cents
                FROM history_index
                WHERE counterparty_key = ? AND direction = ?
                ORDER BY count DESC, last_at DESC, category_id ASC, account_id ASC;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, cp)
                    MemoryStore.bindText(stmt, 2, direction.rawValue)
                },
                map: { stmt in
                    MemoryHistorySummary(
                        counterpartyKey: MemoryStore.columnText(stmt, 0) ?? "",
                        direction: MemoryStore.columnText(stmt, 1) ?? "",
                        categoryId: MemoryStore.columnText(stmt, 2) ?? "",
                        accountId: MemoryStore.columnText(stmt, 3) ?? "",
                        count: Int(sqlite3_column_int(stmt, 4)),
                        lastAt: sqlite3_column_int64(stmt, 5),
                        amountModeCents: MemoryStore.columnInt64(stmt, 6)
                    )
                }
            )
        } catch {
            return []
        }
    }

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

    // MARK: - Diagnostics & Pruning

    func counts() -> MemoryStoreCounts {
        guard let store = readableStore else {
            return MemoryStoreCounts(nodes: 0, edges: 0, evidences: 0, historyRows: 0, formats: 0, ignores: 0)
        }
        return MemoryStoreCounts(
            nodes: (try? countTable(store, "node")) ?? 0,
            edges: (try? countTable(store, "edge")) ?? 0,
            evidences: (try? countTable(store, "evidence")) ?? 0,
            historyRows: (try? countTable(store, "history_index")) ?? 0,
            formats: (try? countTable(store, "format_template")) ?? 0,
            ignores: (try? countTable(store, "ignore_signature")) ?? 0
        )
    }

    @discardableResult
    func runMaintenancePrune() -> Bool {
        guard let store = writableStore else { return false }
        do {
            try store.inTransaction {
                try pruneIfNeeded(store)
            }
            return true
        } catch {
            return false
        }
    }

    // MARK: - Core Graph Mutations (Private)

    private struct EdgeRecord {
        let id: Int64
        let state: MemoryEdgeState
        let confirmations: Int
        let corrections: Int
        let contradictions: Int
        let firstAt: Int64
        let lastAt: Int64
        let payloadJson: String?
    }

    private struct EdgeCandidateRow {
        let targetKey: String
        let targetLabel: String?
        let state: MemoryEdgeState
        let confirmations: Int
        let contradictions: Int
        let lastAt: Int64
    }

    private struct RankedCandidate {
        let targetKey: String
        let targetLabel: String?
        let confidence: MemoryConfidence
        let confirmations: Int
        let lastAt: Int64
    }

    private func applyExplicitCorrection(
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

    private func applyConfirmation(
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

    private func applyRevoke(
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
    private func upsertBankAccountLinkInTransaction(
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

    private func rebuildEdgeFromActiveEvidences(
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

    private func reconcileExclusiveVerifiedGroup(_ store: MemoryStore, fromId: Int64, rel: String, context: String) throws {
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

    private func pruneIfNeeded(_ store: MemoryStore) throws {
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

    private func removeOrphanNodes(_ store: MemoryStore) throws {
        try store.execute("""
            DELETE FROM node WHERE NOT EXISTS (SELECT 1 FROM edge WHERE from_id = node.id)
                               AND NOT EXISTS (SELECT 1 FROM edge WHERE to_id = node.id);
            """)
    }

    // MARK: - Low-level SQL Helpers (Private)

    private func rankCandidates(_ rows: [EdgeCandidateRow], now: Int64) -> [RankedCandidate] {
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

    private func queryEdgeCandidates(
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

    private func findNodeId(_ store: MemoryStore, kind: MemoryNodeKind, key: String, scope: String) throws -> Int64? {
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

    private func upsertNode(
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

    private func findEdge(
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

    private func insertEdge(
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

    private func demoteVerifiedSiblings(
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

    private func evidenceExists(_ store: MemoryStore, edgeId: Int64, eventId: String) throws -> Bool {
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

    private func insertEvidence(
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

    private func countTable(_ store: MemoryStore, _ table: String) throws -> Int {
        try store.query("SELECT COUNT(*) FROM \(table);") { stmt in
            Int(sqlite3_column_int(stmt, 0))
        }.first ?? 0
    }

    private func parseIdentifierKey(_ idKey: String) -> (MemoryIdentifierKind, String)? {
        guard let colon = idKey.firstIndex(of: ":") else { return nil }
        let kindStr = String(idKey[..<colon])
        let suffix = String(idKey[idKey.index(after: colon)...])
        guard let kind = MemoryIdentifierKind(rawValue: kindStr) else { return nil }
        return (kind, suffix)
    }

    private func mergePayload(existing: String?, incoming: MemoryEdgePayload?) -> MemoryEdgePayload? {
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

    private func isSensitive(_ value: String?) -> Bool {
        guard let value, !value.isEmpty else { return false }
        return BankAccountDirectory.containsSensitiveIdentifier(value)
    }

    private func isOrderAfter(_ lhs: (Int64, Int64), _ rhs: (Int64, Int64)?) -> Bool {
        guard let rhs else { return true }
        if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
        return lhs.1 >= rhs.1
    }
}

// MARK: - S12 History Snapshot Extractor (MainActor -> Sendable off-main-thread rebuild)

/// Legge movimenti e categorie in un `ModelContext` proprio, fuori dal main thread (§29.7).
@ModelActor
actor MemoryHistoryReader {
    func makeEntries() -> (entries: [MemoryHistoryEntry], fingerprint: String)? {
        guard let transactions = try? modelContext.fetch(FetchDescriptor<Transaction>()),
              let categories = try? modelContext.fetch(FetchDescriptor<Category>()) else { return nil }
        return MemoryHistoryExtractor.makeEntries(transactions: transactions, categories: categories)
    }
}

nonisolated enum MemoryHistoryExtractor {
    /// Estrae copie `Sendable` dai movimenti SwiftData per ricostruire S12 fuori dal main thread (§29.7).
    /// Esclude trasferimenti, pianificati (`isDone == false`) e non tocca mai scenari «E se» (M22).
    static func makeEntries(
        transactions: [Transaction],
        categories: [Category]
    ) -> (entries: [MemoryHistoryEntry], fingerprint: String) {
        let categoryIdByName = Dictionary(grouping: categories, by: { $0.name.lowercased() })
            .compactMapValues { $0.count == 1 ? $0[0].id.uuidString : nil }
        var entries: [MemoryHistoryEntry] = []
        entries.reserveCapacity(transactions.count)

        for tx in transactions {
            let dateEpoch = Int64(tx.date.timeIntervalSince1970)
            guard tx.isDone, !tx.isTransfer else { continue }
            let cleaned = BankMerchantNameCleaner.clean(tx.name)
            guard let cp = BankMerchantNameCleaner.memoryKey(cleanedMerchant: cleaned) else { continue }
            let direction: BankMovementDirection = tx.transactionType == .entrata ? .in : .out
            let catKey = categoryIdByName[tx.category.lowercased()] ?? ""
            let accKey = tx.account?.id.uuidString ?? ""
            let cents = NSDecimalNumber(decimal: tx.amount * Decimal(100))
                .rounding(accordingToBehavior: NSDecimalNumberHandler(
                    roundingMode: .plain, scale: 0, raiseOnExactness: false,
                    raiseOnOverflow: false, raiseOnUnderflow: false, raiseOnDivideByZero: false
                )).int64Value

            entries.append(MemoryHistoryEntry(
                counterpartyKey: cp,
                direction: direction,
                categoryId: catKey,
                accountId: accKey,
                amountCents: max(0, cents),
                at: dateEpoch,
                isTransfer: false,
                isDone: true
            ))
        }
        return (entries, fingerprint(of: entries))
    }

    /// Impronta stabile fra un avvio e l'altro (FNV-1a 64 bit, ordine indipendente) di tutti i campi che entrano
    /// nell'indice: cambia anche se si modificano categoria, importo, nome, conto o data di un movimento vecchio.
    static func fingerprint(of entries: [MemoryHistoryEntry]) -> String {
        var combined: UInt64 = 0
        for entry in entries {
            var hash: UInt64 = 0xcbf2_9ce4_8422_2325
            let fields = "\(entry.counterpartyKey)|\(entry.direction.rawValue)|\(entry.categoryId)|\(entry.accountId)|\(entry.amountCents)|\(entry.at)"
            for byte in fields.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x0000_0100_0000_01b3
            }
            combined = combined &+ hash
        }
        return "v2|\(entries.count)|\(String(combined, radix: 16))"
    }
}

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
