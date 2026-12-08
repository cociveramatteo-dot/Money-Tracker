import Foundation
import SQLite3

/// Servizio centrale di memoria di sistema S-83n (§29).
/// - Un solo scrittore (l'app in primo piano); gli App Intent aprono istanze `readOnly`.
/// - Isolato per account tramite `memory-v1-<scope>.sqlite`.
/// - Modalita demo: tutte le letture restituiscono vuoto e tutte le scritture sono ignorate.
/// - Nessun testo grezzo di notifica nei log o nello store.
actor MemoryService {
    static let shared = MemoryService(syncDefaultsSuite: MemoryScopeDefaults.appGroupSuite)

    let directoryURL: URL
    let accessMode: MemoryAccessMode
    let limits: MemoryLimits
    let syncDefaultsSuite: String?

    var scope: String
    var demoMode: Bool
    var store: MemoryStore?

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

    func reopenStore() {
        store?.close()
        if demoMode {
            store = nil
        } else {
            store = MemoryStore(directoryURL: directoryURL, scope: scope, accessMode: accessMode, limits: limits)
        }
    }

    var writableStore: MemoryStore? {
        guard !demoMode, let store else { return nil }
        guard store.isWritable else {
            store.recordUnavailableWrite()
            return nil
        }
        return store
    }

    var readableStore: MemoryStore? {
        guard !demoMode, let store, store.isOpen else { return nil }
        return store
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

}
