import Foundation
import CoreFoundation
import Darwin

nonisolated enum WalletDigitMutationResult: Equatable, Sendable {
    case saved
    case invalidDigits
    case duplicateInSameAccount
    case conflictWithAccount(UUID)
    case failed
}

extension BankInboxStore {
    // MARK: - S-93a Wallet + Ultime 4 cifre (regole a–d, duplicati, migrazione)

    nonisolated static func normalizeWalletLast4(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 4, trimmed.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }) else {
            return nil
        }
        return trimmed
    }

    private func walletAccountKey(for accountId: UUID, in map: [String: WalletAccountConfig]) -> String {
        map.keys.first { $0.caseInsensitiveCompare(accountId.uuidString) == .orderedSame } ?? accountId.uuidString
    }

    /// Regole (c) e (d): spegnendo, le cifre non vengono più assegnate; riaccendendo da spento, tutte le 4 cifre registrate si azzerano.
    @discardableResult
    func setWalletAccountEnabled(
        accountId: UUID,
        enabled: Bool,
        walletSourceId: String = BankAccountDirectory.appleWalletSourceId,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        var shouldRevokeMemory = false
        let persistedOK: Bool = {
            guard let fileLock = acquireFileLock() else { return false }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            var map = snapshot.walletAccounts ?? [:]
            let key = walletAccountKey(for: accountId, in: map)
            let current = map[key] ?? WalletAccountConfig(enabled: false, digits: [])
            if !enabled {
                // Regola (c): spento -> nessuna associazione attiva per questo conto
                map[key] = WalletAccountConfig(enabled: false, digits: current.digits)
                shouldRevokeMemory = true
            } else if !current.enabled {
                // Regola (d): riaccensione da spento -> azzera tutte le 4 cifre registrate
                map[key] = WalletAccountConfig(enabled: true, digits: [])
                shouldRevokeMemory = true
            } else {
                // Già acceso: nessuna modifica
                return true
            }
            snapshot.walletAccounts = map
            return persist()
        }()
        guard persistedOK else { return false }
        if shouldRevokeMemory {
            _ = await memoryService.setWalletEnabled(
                accountId: accountId.uuidString,
                enabled: false,
                walletSourceKey: walletSourceId,
                cardSuffixes: [],
                customLast4: nil,
                eventId: "wallet-reset|\(accountId.uuidString)|\(nowEpochSeconds)|\(UUID().uuidString)",
                at: nowEpochSeconds
            )
            await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        }
        return true
    }

    /// Regola (a): aggiunge 4 cifre al conto e accende Wallet per quel conto.
    /// Blocca duplicati sullo stesso conto o su un altro conto attivo salvo `moveFromConflict == true`.
    @discardableResult
    func addWalletDigits(
        _ rawDigits: String,
        for accountId: UUID,
        activeAccountIds: Set<UUID>? = nil,
        moveFromConflict: Bool = false,
        walletSourceId: String = BankAccountDirectory.appleWalletSourceId,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> WalletDigitMutationResult {
        guard !memoryReadOnly else { return .failed }
        guard let digits = Self.normalizeWalletLast4(rawDigits) else { return .invalidDigits }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)

        var removedFromOwner: UUID? = nil
        var clearedOldEdgesForTarget = false
        let mutationResult: WalletDigitMutationResult = {
            guard let fileLock = acquireFileLock() else { return .failed }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            var map = snapshot.walletAccounts ?? [:]
            let targetKey = walletAccountKey(for: accountId, in: map)
            let current = map[targetKey] ?? WalletAccountConfig(enabled: false, digits: [])

            if current.enabled && current.digits.contains(digits) {
                return .duplicateInSameAccount
            }
            if let conflictId = snapshot.walletOwnerAccountId(
                for: digits, excluding: accountId, activeAccountIds: activeAccountIds
            ) {
                if !moveFromConflict {
                    return .conflictWithAccount(conflictId)
                }
                let conflictKey = walletAccountKey(for: conflictId, in: map)
                if var conflictCfg = map[conflictKey] {
                    conflictCfg.digits.removeAll { $0 == digits }
                    map[conflictKey] = conflictCfg
                }
                removedFromOwner = conflictId
            }

            // Se era spento, regola (d) + (a): riparte da zero e inserisce le nuove cifre.
            var nextDigits = current.enabled ? current.digits : []
            if !current.enabled {
                clearedOldEdgesForTarget = true
            }
            if !nextDigits.contains(digits) {
                nextDigits.append(digits)
                nextDigits.sort()
            }
            map[targetKey] = WalletAccountConfig(enabled: true, digits: nextDigits)
            snapshot.walletAccounts = map
            return persist() ? .saved : .failed
        }()

        guard mutationResult == .saved else { return mutationResult }

        if let conflictId = removedFromOwner {
            _ = await memoryService.revokeAccount(
                sourceKey: walletSourceId,
                kind: .walletCard,
                suffix: digits,
                accountId: conflictId.uuidString,
                eventId: "wallet-move-revoke|\(conflictId.uuidString)|\(digits)|\(nowEpochSeconds)|\(UUID().uuidString)",
                at: nowEpochSeconds
            )
        }
        if clearedOldEdgesForTarget {
            _ = await memoryService.setWalletEnabled(
                accountId: accountId.uuidString,
                enabled: false,
                walletSourceKey: walletSourceId,
                cardSuffixes: [],
                customLast4: nil,
                eventId: "wallet-clear-before-add|\(accountId.uuidString)|\(nowEpochSeconds)|\(UUID().uuidString)",
                at: nowEpochSeconds
            )
        }
        _ = await memoryService.verifyAccountAndRevokeSuspended(
            sourceKey: walletSourceId,
            kind: .walletCard,
            suffix: digits,
            accountId: accountId.uuidString,
            eventId: "wallet-add|\(accountId.uuidString)|\(digits)|\(nowEpochSeconds)|\(UUID().uuidString)",
            at: nowEpochSeconds,
            origin: "wallet_manual"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return .saved
    }

    /// Modifica una coppia di 4 cifre esistente per `accountId`.
    @discardableResult
    func editWalletDigits(
        oldDigits: String,
        newRawDigits: String,
        for accountId: UUID,
        activeAccountIds: Set<UUID>? = nil,
        moveFromConflict: Bool = false,
        walletSourceId: String = BankAccountDirectory.appleWalletSourceId,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> WalletDigitMutationResult {
        guard !memoryReadOnly else { return .failed }
        guard let newDigits = Self.normalizeWalletLast4(newRawDigits),
              let cleanOld = Self.normalizeWalletLast4(oldDigits) else { return .invalidDigits }
        if cleanOld == newDigits { return .saved }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)

        var removedFromOwner: UUID? = nil
        let mutationResult: WalletDigitMutationResult = {
            guard let fileLock = acquireFileLock() else { return .failed }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            var map = snapshot.walletAccounts ?? [:]
            let targetKey = walletAccountKey(for: accountId, in: map)
            var current = map[targetKey] ?? WalletAccountConfig(enabled: false, digits: [])
            guard current.enabled, current.digits.contains(cleanOld) else { return .failed }
            if current.digits.contains(newDigits) { return .duplicateInSameAccount }

            if let conflictId = snapshot.walletOwnerAccountId(
                for: newDigits, excluding: accountId, activeAccountIds: activeAccountIds
            ) {
                if !moveFromConflict {
                    return .conflictWithAccount(conflictId)
                }
                let conflictKey = walletAccountKey(for: conflictId, in: map)
                if var conflictCfg = map[conflictKey] {
                    conflictCfg.digits.removeAll { $0 == newDigits }
                    map[conflictKey] = conflictCfg
                }
                removedFromOwner = conflictId
            }

            current.digits.removeAll { $0 == cleanOld }
            current.digits.append(newDigits)
            current.digits.sort()
            map[targetKey] = current
            snapshot.walletAccounts = map
            return persist() ? .saved : .failed
        }()

        guard mutationResult == .saved else { return mutationResult }

        if let conflictId = removedFromOwner {
            _ = await memoryService.revokeAccount(
                sourceKey: walletSourceId,
                kind: .walletCard,
                suffix: newDigits,
                accountId: conflictId.uuidString,
                eventId: "wallet-edit-move-revoke|\(conflictId.uuidString)|\(newDigits)|\(nowEpochSeconds)|\(UUID().uuidString)",
                at: nowEpochSeconds
            )
        }
        _ = await memoryService.revokeAccount(
            sourceKey: walletSourceId,
            kind: .walletCard,
            suffix: cleanOld,
            accountId: accountId.uuidString,
            eventId: "wallet-edit-revoke|\(accountId.uuidString)|\(cleanOld)|\(nowEpochSeconds)|\(UUID().uuidString)",
            at: nowEpochSeconds
        )
        _ = await memoryService.verifyAccountAndRevokeSuspended(
            sourceKey: walletSourceId,
            kind: .walletCard,
            suffix: newDigits,
            accountId: accountId.uuidString,
            eventId: "wallet-edit-add|\(accountId.uuidString)|\(newDigits)|\(nowEpochSeconds)|\(UUID().uuidString)",
            at: nowEpochSeconds,
            origin: "wallet_manual"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return .saved
    }

    /// Elimina una voce di 4 cifre dal conto.
    @discardableResult
    func removeWalletDigits(
        _ rawDigits: String,
        for accountId: UUID,
        walletSourceId: String = BankAccountDirectory.appleWalletSourceId,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly, let digits = Self.normalizeWalletLast4(rawDigits) else { return false }
        let persistedOK: Bool = {
            guard let fileLock = acquireFileLock() else { return false }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            var map = snapshot.walletAccounts ?? [:]
            let key = walletAccountKey(for: accountId, in: map)
            guard var current = map[key] else { return true }
            current.digits.removeAll { $0 == digits }
            map[key] = current
            snapshot.walletAccounts = map
            return persist()
        }()
        guard persistedOK else { return false }
        _ = await memoryService.revokeAccount(
            sourceKey: walletSourceId,
            kind: .walletCard,
            suffix: digits,
            accountId: accountId.uuidString,
            eventId: "wallet-remove|\(accountId.uuidString)|\(digits)|\(nowEpochSeconds)|\(UUID().uuidString)",
            at: nowEpochSeconds
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return true
    }

    /// Nomi delle carte di un conto, scritti a mano. Lista vuota = Wallet spento su quel conto.
    @discardableResult
    func saveWalletNames(_ names: [String], for accountId: UUID) async -> Bool {
        guard !memoryReadOnly, let fileLock = acquireFileLock() else { return false }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        snapshot.setWalletNames(names.compactMap(BankInboxSnapshot.walletCardName(from:)), for: accountId)
        return persist()
    }

    /// Salvataggio atomico della configurazione Wallet da «Modifica conto» / «Nuovo conto».
    @discardableResult
    func saveWalletAccountConfig(
        accountId: UUID,
        enabled: Bool,
        digits rawDigits: [String],
        activeAccountIds: Set<UUID>? = nil,
        moveConflictingDigits: Bool = false,
        walletSourceId: String = BankAccountDirectory.appleWalletSourceId,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> WalletDigitMutationResult {
        guard !memoryReadOnly else { return .failed }
        var normalizedDigits: [String] = []
        if enabled {
            for raw in rawDigits {
                guard let clean = Self.normalizeWalletLast4(raw) else { return .invalidDigits }
                if !normalizedDigits.contains(clean) {
                    normalizedDigits.append(clean)
                }
            }
            normalizedDigits.sort()
        }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)

        var removedFromOwners: [(UUID, String)] = []
        var removedFromTarget: [String] = []
        let mutationResult: WalletDigitMutationResult = {
            guard let fileLock = acquireFileLock() else { return .failed }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            var map = snapshot.walletAccounts ?? [:]
            let targetKey = walletAccountKey(for: accountId, in: map)
            let previous = map[targetKey] ?? WalletAccountConfig(enabled: false, digits: [])

            if enabled {
                for d in normalizedDigits {
                    if let conflictId = snapshot.walletOwnerAccountId(
                        for: d, excluding: accountId, activeAccountIds: activeAccountIds
                    ) {
                        if !moveConflictingDigits {
                            return .conflictWithAccount(conflictId)
                        }
                        let cKey = walletAccountKey(for: conflictId, in: map)
                        if var cCfg = map[cKey] {
                            cCfg.digits.removeAll { $0 == d }
                            map[cKey] = cCfg
                        }
                        removedFromOwners.append((conflictId, d))
                    }
                }
                removedFromTarget = previous.digits.filter { !normalizedDigits.contains($0) }
                map[targetKey] = WalletAccountConfig(enabled: true, digits: normalizedDigits)
            } else {
                removedFromTarget = previous.digits
                map[targetKey] = WalletAccountConfig(enabled: false, digits: previous.digits)
            }
            snapshot.walletAccounts = map
            return persist() ? .saved : .failed
        }()

        guard mutationResult == .saved else { return mutationResult }

        for (ownerId, d) in removedFromOwners {
            _ = await memoryService.revokeAccount(
                sourceKey: walletSourceId,
                kind: .walletCard,
                suffix: d,
                accountId: ownerId.uuidString,
                eventId: "wallet-save-move|\(ownerId.uuidString)|\(d)|\(nowEpochSeconds)|\(UUID().uuidString)",
                at: nowEpochSeconds
            )
        }
        if !enabled {
            _ = await memoryService.setWalletEnabled(
                accountId: accountId.uuidString,
                enabled: false,
                walletSourceKey: walletSourceId,
                cardSuffixes: [],
                customLast4: nil,
                eventId: "wallet-save-off|\(accountId.uuidString)|\(nowEpochSeconds)|\(UUID().uuidString)",
                at: nowEpochSeconds
            )
        } else {
            for old in removedFromTarget {
                _ = await memoryService.revokeAccount(
                    sourceKey: walletSourceId,
                    kind: .walletCard,
                    suffix: old,
                    accountId: accountId.uuidString,
                    eventId: "wallet-save-revoke|\(accountId.uuidString)|\(old)|\(nowEpochSeconds)|\(UUID().uuidString)",
                    at: nowEpochSeconds
                )
            }
            for d in normalizedDigits {
                _ = await memoryService.verifyAccountAndRevokeSuspended(
                    sourceKey: walletSourceId,
                    kind: .walletCard,
                    suffix: d,
                    accountId: accountId.uuidString,
                    eventId: "wallet-save-verify|\(accountId.uuidString)|\(d)|\(nowEpochSeconds)|\(UUID().uuidString)",
                    at: nowEpochSeconds,
                    origin: "wallet_manual"
                )
            }
        }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return .saved
    }

    /// Migrazione una tantum sicura (S-93a): conserva tutte le associazioni esistenti con 4 cifre numeriche
    /// (accendendo il conto per Wallet), ignorando in sicurezza profili banca, `sourceOnly`, `alias` e suffissi non numerici.
    @discardableResult
    func migrateWalletAssociationsIfNeeded(
        activeAccountIds: Set<UUID>? = nil,
        walletSourceId: String = BankAccountDirectory.appleWalletSourceId,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        let memStatus = await memoryService.storeStatus()
        guard memStatus != .disabledDemo else { return false }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)

        struct Candidate {
            let accountId: UUID
            let digits: String
            let priority: Int // maggiore = più prioritario
            let updatedAt: Int64
        }

        var newlyVerified: [(UUID, String)] = []
        let migrated: Bool = {
            guard let fileLock = acquireFileLock() else { return false }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            if (snapshot.walletMigrationVersion ?? 0) >= 1 { return false }

            var candidates: [Candidate] = []
            func eligible(_ id: UUID) -> Bool {
                activeAccountIds == nil || activeAccountIds?.contains(id) == true
            }

            for edge in snapshot.associationEdges ?? [] {
                guard edge.enabled,
                      edge.state == .verified || edge.state == .assumed,
                      eligible(edge.accountId),
                      edge.kind == .walletCard || edge.kind == .card || edge.kind == .account,
                      let digits = Self.normalizeWalletLast4(edge.suffix) else { continue }
                let prio: Int = switch (edge.kind, edge.state) {
                case (.walletCard, .verified): 5
                case (.card, .verified): 4
                case (.walletCard, .assumed): 3
                case (.account, .verified): 2
                default: 1
                }
                candidates.append(Candidate(accountId: edge.accountId, digits: digits, priority: prio, updatedAt: edge.lastAtEpochSeconds))
            }

            for link in snapshot.accountLinks ?? [] {
                guard link.enabled,
                      eligible(link.accountId),
                      link.kind == .walletCard || link.kind == .card || link.kind == .account,
                      let digits = Self.normalizeWalletLast4(link.suffix) else { continue }
                let prio: Int = switch (link.kind, link.verified) {
                case (.walletCard, true): 5
                case (.card, true): 4
                case (.walletCard, false): 2
                default: 1
                }
                candidates.append(Candidate(accountId: link.accountId, digits: digits, priority: prio, updatedAt: link.updatedAtEpochSeconds))
            }

            for legacy in snapshot.cardLinks {
                guard let id = UUID(uuidString: legacy.accountId),
                      eligible(id),
                      let raw = legacy.last4,
                      let digits = Self.normalizeWalletLast4(raw) else { continue }
                candidates.append(Candidate(accountId: id, digits: digits, priority: 1, updatedAt: 0))
            }

            // Dedup deterministico per cifre: stesse 4 cifre non possono puntare a due conti
            var winnerByDigits: [String: Candidate] = [:]
            for c in candidates {
                if let existing = winnerByDigits[c.digits] {
                    let better = (c.priority > existing.priority) ||
                        (c.priority == existing.priority && c.updatedAt > existing.updatedAt) ||
                        (c.priority == existing.priority && c.updatedAt == existing.updatedAt &&
                            c.accountId.uuidString < existing.accountId.uuidString)
                    if better { winnerByDigits[c.digits] = c }
                } else {
                    winnerByDigits[c.digits] = c
                }
            }

            var map = snapshot.walletAccounts ?? [:]
            for (digits, winner) in winnerByDigits {
                let key = walletAccountKey(for: winner.accountId, in: map)
                var cfg = map[key] ?? WalletAccountConfig(enabled: true, digits: [])
                cfg.enabled = true
                if !cfg.digits.contains(digits) {
                    cfg.digits.append(digits)
                    cfg.digits.sort()
                }
                map[key] = cfg
                newlyVerified.append((winner.accountId, digits))
            }

            snapshot.walletAccounts = map
            snapshot.walletMigrationVersion = 1
            return persist()
        }()

        guard migrated else { return false }
        for (accId, digits) in newlyVerified {
            _ = await memoryService.verifyAccountAndRevokeSuspended(
                sourceKey: walletSourceId,
                kind: .walletCard,
                suffix: digits,
                accountId: accId.uuidString,
                eventId: "wallet-migrate-v1|\(accId.uuidString)|\(digits)",
                at: nowEpochSeconds,
                origin: "wallet_migration"
            )
        }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return true
    }

    // MARK: - Strato 3 & Wallet Actions (§27, S-83w1)

    /// Risposta «Sì» a una domanda in linea (A05 «La carta ••X è di Y?», W04 «Nel Wallet ••9876 è ••1234 di X?»).
    @discardableResult
    func verifyIdentifierLink(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID,
        eventId: String = "inline|\(UUID().uuidString)",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly,
              let normalized = kind.normalizedSuffix(suffix) else { return false }
        let ok = await memoryService.verifyAccountAndRevokeSuspended(
            sourceKey: sourceId,
            kind: MemoryIdentifierKind(kind),
            suffix: normalized,
            accountId: accountId.uuidString,
            eventId: eventId,
            at: nowEpochSeconds,
            origin: "inline_question"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Registra un collegamento `assumed` (usato da Wallet / test W01, W10, W11).
    @discardableResult
    func recordAssumedIdentifierLink(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID,
        eventId: String = "assumed|\(UUID().uuidString)",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly,
              let normalized = kind.normalizedSuffix(suffix) else { return false }
        let ok = await memoryService.recordAssumedAccount(
            sourceKey: sourceId,
            kind: MemoryIdentifierKind(kind),
            suffix: normalized,
            accountId: accountId.uuidString,
            eventId: eventId,
            at: nowEpochSeconds,
            origin: "wallet"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Aggiunge un conto a `scope(source)` (§27.2.5, A07, A11).
    @discardableResult
    func recordSourceScope(
        sourceId: String,
        accountId: UUID,
        eventId: String = "scope|\(UUID().uuidString)",
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        let ok = await memoryService.recordSourceScope(
            sourceKey: sourceId,
            accountId: accountId.uuidString,
            eventId: eventId,
            at: nowEpochSeconds,
            origin: "scope"
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Interruttore «Pagamenti col telefono (Wallet)» in Conti (§27.4, W01).
    @discardableResult
    func setWalletEnabled(
        accountId: UUID,
        enabled: Bool,
        walletSourceId: String = BankAccountDirectory.appleWalletSourceId,
        customLast4: String? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> Bool {
        guard !memoryReadOnly else { return false }
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let verifiedCardSuffixes = (snapshot.associationEdges ?? [])
            .filter { $0.accountId == accountId && $0.kind == .card && $0.state == .verified && $0.enabled }
            .map(\.suffix)
        let ok = await memoryService.setWalletEnabled(
            accountId: accountId.uuidString,
            enabled: enabled,
            walletSourceKey: walletSourceId,
            cardSuffixes: verifiedCardSuffixes,
            customLast4: customLast4,
            eventId: "wallet-toggle|\(accountId.uuidString)|\(nowEpochSeconds)",
            at: nowEpochSeconds
        )
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return ok
    }

    /// Verifica col primo pagamento vero (§27.4, W03): se una coppia Wallet+banca ha un `walletCard` `assumed`
    /// verso lo stesso conto verificato della banca, lo promuove automaticamente a `verified` senza domande.
    @discardableResult
    func reconcileWalletPairs(
        activeAccountIDs: Set<UUID>,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> [BankWalletPairMatch] {
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        let edges = snapshot.activeAssociationEdges
        let pairs = BankWalletPairing.pairs(
            in: snapshot.activeDrafts,
            edges: edges,
            activeAccountIDs: activeAccountIDs,
            suspendedSourceOnlyRules: snapshot.suspendedAccountRules ?? []
        )
        guard !memoryReadOnly else { return pairs }
        var promoted = false
        for pair in pairs {
            if let suffix = pair.autoVerifyWalletSuffix, let bankAccId = pair.bankAccountId,
               let walletDraft = snapshot.activeDrafts.first(where: { $0.id == pair.walletDraftId }) {
                let ok = await memoryService.promoteAssumedWalletCard(
                    walletSourceKey: walletDraft.sourceId,
                    suffix: suffix,
                    accountId: bankAccId.uuidString,
                    eventId: "wallet-auto-verify|\(pair.walletDraftId)|\(pair.bankDraftId)",
                    at: nowEpochSeconds
                )
                if ok { promoted = true }
            }
        }
        if promoted {
            await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        }
        return pairs
    }

    /// «Tieni uno solo» su coppia Wallet + banca (§27.4, W03, W04, W08):
    /// resta la bozza della banca (che eredita l'esercente del Wallet se il suo è vuoto),
    /// la bozza Wallet diventa `dismissed` con `duplicateOfId = bankDraftId`.
    @discardableResult
    func keepOneWalletPair(
        walletDraftId: String,
        bankDraftId: String,
        verifyDeviceCard: (walletSourceId: String, walletSuffix: String, accountId: UUID)? = nil,
        nowEpochSeconds: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> BankDraftItem? {
        if let link = verifyDeviceCard, !memoryReadOnly {
            _ = await memoryService.verifyAccountAndRevokeSuspended(
                sourceKey: link.walletSourceId,
                kind: .walletCard,
                suffix: link.walletSuffix,
                accountId: link.accountId.uuidString,
                eventId: "wallet-device-link|\(walletDraftId)|\(bankDraftId)",
                at: nowEpochSeconds,
                origin: "wallet_pair_question"
            )
        }
        let keptBank: BankDraftItem? = {
            guard let fileLock = acquireFileLock() else { return nil }
            defer { releaseFileLock(fileLock) }
            reloadInboxFileOnly()
            guard let wIdx = snapshot.drafts.firstIndex(where: { $0.id == walletDraftId }),
                  let bIdx = snapshot.drafts.firstIndex(where: { $0.id == bankDraftId }) else { return nil }
            let wallet = snapshot.drafts[wIdx]
            let bankHasNoMerchant = snapshot.drafts[bIdx].cleanedMerchant?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
            if bankHasNoMerchant, let wCleaned = wallet.cleanedMerchant, !wCleaned.isEmpty {
                snapshot.drafts[bIdx].rawMerchant = wallet.rawMerchant
                snapshot.drafts[bIdx].cleanedMerchant = wCleaned
                snapshot.drafts[bIdx].merchantKey = wallet.merchantKey
                snapshot.drafts[bIdx].displayName = wallet.displayName.isEmpty ? wCleaned : wallet.displayName
                snapshot.drafts[bIdx].merchantInheritedFromWallet = true
            }
            snapshot.drafts[bIdx].possibleDuplicateOfId = nil
            snapshot.drafts[wIdx].status = .dismissed
            snapshot.drafts[wIdx].maskedText = nil
            snapshot.drafts[wIdx].resolvedAtEpochSeconds = nowEpochSeconds
            snapshot.drafts[wIdx].duplicateOfId = bankDraftId
            snapshot.drafts[wIdx].possibleDuplicateOfId = bankDraftId
            persist()
            return snapshot.drafts[bIdx]
        }()
        await syncAccountLinksFromMemory(nowEpochSeconds: nowEpochSeconds)
        return keptBank
    }

    /// «Sono due pagamenti» su coppia Wallet + banca (§27.4): separa le due bozze.
    func separateWalletPair(walletDraftId: String, bankDraftId: String) {
        guard let fileLock = acquireFileLock() else { return }
        defer { releaseFileLock(fileLock) }
        reloadInboxFileOnly()
        if let wIdx = snapshot.drafts.firstIndex(where: { $0.id == walletDraftId }) {
            snapshot.drafts[wIdx].walletPairDismissed = true
            if snapshot.drafts[wIdx].possibleDuplicateOfId == bankDraftId {
                snapshot.drafts[wIdx].possibleDuplicateOfId = nil
            }
        }
        if let bIdx = snapshot.drafts.firstIndex(where: { $0.id == bankDraftId }) {
            snapshot.drafts[bIdx].walletPairDismissed = true
            if snapshot.drafts[bIdx].possibleDuplicateOfId == walletDraftId {
                snapshot.drafts[bIdx].possibleDuplicateOfId = nil
            }
        }
        persist()
    }

    func accountLinkState(
        sourceId: String,
        kind: BankAccountIdentifierKind,
        suffix: String,
        accountId: UUID
    ) async -> MemoryEdgeState? {
        guard let normalized = kind.normalizedSuffix(suffix) else { return nil }
        return await memoryService.accountLinkState(
            sourceKey: sourceId,
            kind: MemoryIdentifierKind(kind),
            suffix: normalized,
            accountId: accountId.uuidString
        )
    }

}
