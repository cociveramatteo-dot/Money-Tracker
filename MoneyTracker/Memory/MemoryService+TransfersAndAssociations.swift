import Foundation
import SQLite3

extension MemoryService {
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

    func recordOrRestoreAssumedWalletCard(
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

}
