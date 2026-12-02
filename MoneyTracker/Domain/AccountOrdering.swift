import Foundation
import SwiftData

// MARK: - R-14: Categorie conto separate (Liquidità · Risparmi · Investimenti) e ordinamento conti

enum AccountCategoryGroup: String, CaseIterable, Codable, Identifiable, Sendable {
    case liquidity   = "liquidity"
    case savings     = "savings"
    case investments = "investments"

    var id: String { rawValue }

    static let defaultOrder: [AccountCategoryGroup] = [.liquidity, .savings, .investments]

    static func group(for type: AccountType) -> AccountCategoryGroup {
        switch type {
        case .contanti, .carta, .conto: return .liquidity
        case .risparmio:                return .savings
        case .investimento:             return .investments
        }
    }

    static func group(forRawType raw: String) -> AccountCategoryGroup {
        let normalized = normalizeLegacyAccountType(raw)
        return group(for: AccountType(rawValue: normalized) ?? .conto)
    }

    /// Migrazione prudente V4→V5: preserva sempre `.risparmio` e `.investimento`; eventuali valori legacy
    /// unificati ("Risparmio e investimenti" / "Risparmi e investimenti") vengono normalizzati a "Risparmio"
    /// senza toccare saldi né transazioni.
    nonisolated static func normalizeLegacyAccountType(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = trimmed.lowercased()
        if lowered == "risparmio e investimenti" || lowered == "risparmi e investimenti" {
            return AccountType.risparmio.rawValue
        }
        return trimmed
    }

    var localizedTitle: String {
        switch self {
        case .liquidity:   return NSLocalizedString("Liquidità", comment: "Liquidity accounts group")
        case .savings:     return NSLocalizedString("account_group_savings", value: "Risparmi", comment: "Savings accounts group")
        case .investments: return NSLocalizedString("account_group_investments", value: "Investimenti", comment: "Investments accounts group")
        }
    }

    var dotColorCategoryProxy: String {
        switch self {
        case .liquidity:   return "Salute"
        case .savings:     return "Risparmio"
        case .investments: return "Svago"
        }
    }
}

enum HomeAccountSortMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case custom      = "custom"
    case balanceDesc = "balance_desc"
    case balanceAsc  = "balance_asc"
    case nameAsc     = "name_asc"
    case nameDesc    = "name_desc"

    var id: String { rawValue }

    static let appStorageKey = "homeAccountSortMode"

    static func from(raw: String) -> HomeAccountSortMode {
        HomeAccountSortMode(rawValue: raw) ?? .custom
    }

    var localizedTitle: String {
        switch self {
        case .custom:      return NSLocalizedString("account_sort_custom", value: "Personalizzato", comment: "Custom account order")
        case .balanceDesc: return NSLocalizedString("account_sort_balance_desc", value: "Saldo ↓", comment: "Balance descending")
        case .balanceAsc:  return NSLocalizedString("account_sort_balance_asc", value: "Saldo ↑", comment: "Balance ascending")
        case .nameAsc:     return NSLocalizedString("account_sort_name_asc", value: "Nome A–Z", comment: "Name A-Z")
        case .nameDesc:    return NSLocalizedString("account_sort_name_desc", value: "Nome Z–A", comment: "Name Z-A")
        }
    }
}

enum AccountsDisplayMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case byCategory = "by_category"
    case flat       = "flat"

    var id: String { rawValue }
}

enum AccountGroupSortMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case custom     = "custom"
    case amountDesc = "amount_desc"
    case amountAsc  = "amount_asc"

    var id: String { rawValue }

    func toggledAmountDirection() -> AccountGroupSortMode {
        switch self {
        case .amountDesc: return .amountAsc
        case .amountAsc, .custom: return .amountDesc
        }
    }
}

struct AccountsTabOrderState: Codable, Equatable, Sendable {
    static let storageKey = "accountsTabOrderStateV5"

    var mode: AccountsDisplayMode = .byCategory
    var categoryOrder: [AccountCategoryGroup] = AccountCategoryGroup.defaultOrder
    var categorySortModes: [String: AccountGroupSortMode] = [:]
    var categoryCustomIds: [String: [String]] = [:]
    var flatSortMode: AccountGroupSortMode = .custom
    var flatCustomIds: [String] = []
    var archivedSortMode: AccountGroupSortMode = .custom
    var archivedCustomIds: [String] = []

    var normalizedCategoryOrder: [AccountCategoryGroup] {
        var seen = Set<AccountCategoryGroup>()
        var result: [AccountCategoryGroup] = []
        for g in categoryOrder where seen.insert(g).inserted {
            result.append(g)
        }
        for g in AccountCategoryGroup.defaultOrder where seen.insert(g).inserted {
            result.append(g)
        }
        return result
    }

    func sortMode(for group: AccountCategoryGroup) -> AccountGroupSortMode {
        categorySortModes[group.rawValue] ?? .custom
    }

    mutating func setSortMode(_ mode: AccountGroupSortMode, for group: AccountCategoryGroup) {
        categorySortModes[group.rawValue] = mode
    }

    func customIds(for group: AccountCategoryGroup) -> [String] {
        categoryCustomIds[group.rawValue] ?? []
    }

    mutating func setCustomIds(_ ids: [String], for group: AccountCategoryGroup) {
        categoryCustomIds[group.rawValue] = ids
    }

    func encodedJSON() -> String {
        guard let data = try? JSONEncoder().encode(self),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    static func decode(from json: String) -> AccountsTabOrderState {
        guard !json.isEmpty,
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(AccountsTabOrderState.self, from: data) else {
            return AccountsTabOrderState()
        }
        return decoded
    }

    /// Salva anche nella tabella SwiftData SchemaV5 `AccountOrderConfig` per durabilità cross-migrazione.
    @MainActor
    static func persist(_ state: AccountsTabOrderState, in context: ModelContext, defaults: UserDefaults = .standard) {
        let json = state.encodedJSON()
        defaults.set(json, forKey: storageKey)
        let key = storageKey
        if let existing = (try? context.fetch(FetchDescriptor<AccountOrderConfig>(predicate: #Predicate { $0.key == key })))?.first {
            existing.payloadJson = json
            existing.updatedAt = Date()
        } else {
            context.insert(AccountOrderConfig(key: key, payloadJson: json))
        }
        context.safeSave()
    }
}

enum AccountOrdering {
    /// Ordina i conti visibili in Home in base al modo scelto dall'utente.
    static func orderHome<T>(
        accounts: [T],
        savedIds: [String],
        mode: HomeAccountSortMode,
        id: (T) -> String,
        name: (T) -> String,
        balance: (T) -> Decimal
    ) -> [T] {
        let visible: [T]
        if savedIds.isEmpty {
            visible = accounts
        } else {
            let map = Dictionary(uniqueKeysWithValues: accounts.map { (id($0), $0) })
            visible = savedIds.compactMap { map[$0] }
        }
        switch mode {
        case .custom:
            if savedIds.isEmpty {
                return Array(visible.sorted { balance($0) > balance($1) }.prefix(3))
            }
            return visible
        case .balanceDesc:
            return visible.sorted {
                let b0 = balance($0), b1 = balance($1)
                if b0 != b1 { return b0 > b1 }
                return name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending
            }
        case .balanceAsc:
            return visible.sorted {
                let b0 = balance($0), b1 = balance($1)
                if b0 != b1 { return b0 < b1 }
                return name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending
            }
        case .nameAsc:
            return visible.sorted {
                name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending
            }
        case .nameDesc:
            return visible.sorted {
                name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedDescending
            }
        }
    }

    /// Ordina un elenco di conti secondo una modalità (`custom` / `amountDesc` / `amountAsc`).
    /// Include TUTTI i conti passati (compresi quelli esclusi dal totale).
    static func orderList<T>(
        accounts: [T],
        sortMode: AccountGroupSortMode,
        customIds: [String],
        id: (T) -> String,
        name: (T) -> String,
        balance: (T) -> Decimal,
        isExcluded: (T) -> Bool
    ) -> [T] {
        switch sortMode {
        case .amountDesc:
            return accounts.sorted {
                let b0 = balance($0), b1 = balance($1)
                if b0 != b1 { return b0 > b1 }
                return name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending
            }
        case .amountAsc:
            return accounts.sorted {
                let b0 = balance($0), b1 = balance($1)
                if b0 != b1 { return b0 < b1 }
                return name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending
            }
        case .custom:
            if customIds.isEmpty {
                // Default storico: prima inclusi, poi esclusi, conservando l'ordine relativo
                let inc = accounts.filter { !isExcluded($0) }
                let exc = accounts.filter { isExcluded($0) }
                return inc + exc
            }
            let rank = Dictionary(uniqueKeysWithValues: customIds.enumerated().map { ($1, $0) })
            return accounts.enumerated().sorted { lhs, rhs in
                let r0 = rank[id(lhs.element)]
                let r1 = rank[id(rhs.element)]
                switch (r0, r1) {
                case let (a?, b?): return a < b
                case (_?, nil):    return true
                case (nil, _?):    return false
                case (nil, nil):   return lhs.offset < rhs.offset
                }
            }.map(\.element)
        }
    }

    /// Restituisce i gruppi attivi nell'ordine categorie scelto, ciascuno con i propri conti ordinati.
    static func orderedGroups<T>(
        activeAccounts: [T],
        state: AccountsTabOrderState,
        id: (T) -> String,
        name: (T) -> String,
        group: (T) -> AccountCategoryGroup,
        balance: (T) -> Decimal,
        isExcluded: (T) -> Bool
    ) -> [(group: AccountCategoryGroup, accounts: [T])] {
        state.normalizedCategoryOrder.compactMap { cat in
            let subset = activeAccounts.filter { group($0) == cat }
            guard !subset.isEmpty else { return nil }
            let sorted = orderList(
                accounts: subset,
                sortMode: state.sortMode(for: cat),
                customIds: state.customIds(for: cat),
                id: id, name: name, balance: balance, isExcluded: isExcluded
            )
            return (cat, sorted)
        }
    }

    /// Sposta un conto strettamente dentro la propria categoria (impedisce di uscire dalla categoria).
    static func moveWithinCategory(
        ids: [String],
        allowedIdsInCategory: Set<String>,
        fromIndex: Int,
        toIndex: Int
    ) -> [String] {
        var filtered = ids.filter { allowedIdsInCategory.contains($0) }
        guard fromIndex >= 0, fromIndex < filtered.count,
              toIndex >= 0, toIndex < filtered.count,
              fromIndex != toIndex else {
            return filtered
        }
        let item = filtered.remove(at: fromIndex)
        filtered.insert(item, at: toIndex)
        return filtered
    }
}
