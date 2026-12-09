import Foundation
import SQLite3
import SwiftData

extension MemoryService {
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

    // MARK: - S-93a Estensioni memoria manuale (conto + importo ricorrente + aggiornamento immediato)

    /// Registra immediatamente un movimento manuale completato in `history_index` senza attendere il riavvio dell'app.
    @discardableResult
    func recordManualMovement(
        counterpartyKey: String,
        direction: BankMovementDirection,
        categoryId: String,
        accountId: String,
        amountCents: Int64,
        at: Int64
    ) -> Bool {
        guard let store = writableStore, direction != .unknown else { return false }
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        guard !cp.isEmpty, !isSensitive(cp) else { return false }
        let cleanCat = categoryId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAcc = accountId.trimmingCharacters(in: .whitespacesAndNewlines)
        let validCents: Int64? = amountCents > 0 ? amountCents : nil
        do {
            return try store.inTransaction {
                let existing = try store.query(
                    """
                    SELECT count, last_at, amount_mode_cents
                    FROM history_index
                    WHERE counterparty_key = ? AND direction = ? AND category_id = ? AND account_id = ?
                    LIMIT 1;
                    """,
                    bind: { stmt in
                        MemoryStore.bindText(stmt, 1, cp)
                        MemoryStore.bindText(stmt, 2, direction.rawValue)
                        MemoryStore.bindText(stmt, 3, cleanCat)
                        MemoryStore.bindText(stmt, 4, cleanAcc)
                    },
                    map: { stmt in
                        (Int(sqlite3_column_int(stmt, 0)), sqlite3_column_int64(stmt, 1), MemoryStore.columnInt64(stmt, 2))
                    }
                ).first
                if let prev = existing {
                    let nextMode = validCents ?? prev.2
                    try store.step(
                        """
                        UPDATE history_index
                        SET count = ?, last_at = MAX(?, ?), amount_mode_cents = ?
                        WHERE counterparty_key = ? AND direction = ? AND category_id = ? AND account_id = ?;
                        """,
                        bind: { stmt in
                            sqlite3_bind_int(stmt, 1, Int32(prev.0 + 1))
                            sqlite3_bind_int64(stmt, 2, prev.1)
                            sqlite3_bind_int64(stmt, 3, at)
                            MemoryStore.bindInt64(stmt, 4, nextMode)
                            MemoryStore.bindText(stmt, 5, cp)
                            MemoryStore.bindText(stmt, 6, direction.rawValue)
                            MemoryStore.bindText(stmt, 7, cleanCat)
                            MemoryStore.bindText(stmt, 8, cleanAcc)
                        }
                    )
                } else {
                    try store.step(
                        """
                        INSERT INTO history_index(counterparty_key, direction, category_id, account_id, count, last_at, amount_mode_cents)
                        VALUES(?, ?, ?, ?, 1, ?, ?);
                        """,
                        bind: { stmt in
                            MemoryStore.bindText(stmt, 1, cp)
                            MemoryStore.bindText(stmt, 2, direction.rawValue)
                            MemoryStore.bindText(stmt, 3, cleanCat)
                            MemoryStore.bindText(stmt, 4, cleanAcc)
                            sqlite3_bind_int64(stmt, 5, at)
                            MemoryStore.bindInt64(stmt, 6, validCents)
                        }
                    )
                }
                try store.setMeta("history_fingerprint", value: "")
                return true
            }
        } catch {
            return false
        }
    }

    /// Suggerisce il conto più frequente (a parità, il più recente) usato per questa controparte e direzione.
    func suggestAccountFromHistory(
        counterpartyKey: String,
        direction: BankMovementDirection,
        activeAccountIds: Set<String>
    ) -> String? {
        guard let store = readableStore, direction != .unknown, !activeAccountIds.isEmpty else { return nil }
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        guard !cp.isEmpty else { return nil }
        do {
            let rows = try store.query(
                """
                SELECT account_id, SUM(count) AS total_count, MAX(last_at) AS max_last_at
                FROM history_index
                WHERE counterparty_key = ? AND direction = ? AND account_id != ''
                GROUP BY account_id
                ORDER BY total_count DESC, max_last_at DESC, account_id ASC;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, cp)
                    MemoryStore.bindText(stmt, 2, direction.rawValue)
                },
                map: { stmt in MemoryStore.columnText(stmt, 0) ?? "" }
            )
            let lowerActive = Dictionary(activeAccountIds.map { ($0.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
            for raw in rows {
                if let matched = lowerActive[raw.lowercased()] {
                    return matched
                }
            }
            return nil
        } catch {
            return nil
        }
    }

    /// Suggerisce l'importo ricorrente (in centesimi) per una controparte registrata almeno `minCount` volte.
    func suggestRecurringAmountFromHistory(
        counterpartyKey: String,
        direction: BankMovementDirection,
        minCount: Int = 2
    ) -> Int64? {
        guard let store = readableStore, direction != .unknown, minCount >= 1 else { return nil }
        let cp = MemoryScope.normalizedKey(counterpartyKey)
        guard !cp.isEmpty else { return nil }
        do {
            let rows = try store.query(
                """
                SELECT amount_mode_cents, SUM(count) AS total_count, MAX(last_at) AS max_last_at
                FROM history_index
                WHERE counterparty_key = ? AND direction = ? AND amount_mode_cents IS NOT NULL AND amount_mode_cents > 0
                GROUP BY amount_mode_cents
                ORDER BY total_count DESC, max_last_at DESC, amount_mode_cents ASC
                LIMIT 1;
                """,
                bind: { stmt in
                    MemoryStore.bindText(stmt, 1, cp)
                    MemoryStore.bindText(stmt, 2, direction.rawValue)
                },
                map: { stmt in
                    (sqlite3_column_int64(stmt, 0), Int(sqlite3_column_int(stmt, 1)))
                }
            )
            guard let top = rows.first, top.0 > 0, top.1 >= minCount else { return nil }
            return top.0
        } catch {
            return nil
        }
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

