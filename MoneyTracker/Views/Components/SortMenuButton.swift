import SwiftUI
import SwiftData

// MARK: - R-08: Ordinamento riusabile per Movimenti, Budget e Obiettivi

protocol SortOptionKey: RawRepresentable, CaseIterable, Hashable where RawValue == String {
    var localizedTitle: String { get }
    var defaultAscending: Bool { get }
    static var defaultKey: Self { get }
}

struct SortSpec<Key: SortOptionKey>: Equatable {
    var key: Key
    var ascending: Bool

    static var `default`: SortSpec<Key> {
        SortSpec(key: Key.defaultKey, ascending: Key.defaultKey.defaultAscending)
    }

    var isDefault: Bool {
        key == Key.defaultKey && ascending == Key.defaultKey.defaultAscending
    }

    /// Toccando la stessa voce inverte la direzione (su/giù); toccandone un'altra
    /// imposta quella voce con la sua direzione naturale.
    mutating func select(_ newKey: Key) {
        if key == newKey {
            ascending.toggle()
        } else {
            key = newKey
            ascending = newKey.defaultAscending
        }
    }
}

enum MovementSortKey: String, SortOptionKey {
    case date     = "date"
    case amount   = "amount"
    case name     = "name"
    case category = "category"

    var localizedTitle: String {
        switch self {
        case .date:     return NSLocalizedString("Data", comment: "Sort by date")
        case .amount:   return NSLocalizedString("Importo", comment: "Sort by amount")
        case .name:     return NSLocalizedString("Nome", comment: "Sort by name")
        case .category: return NSLocalizedString("Categoria", comment: "Sort by category")
        }
    }

    var defaultAscending: Bool {
        switch self {
        case .date, .amount:   return false
        case .name, .category: return true
        }
    }

    static var defaultKey: MovementSortKey { .date }
}

enum BudgetSortKey: String, SortOptionKey {
    case usage = "usage"
    case limit = "limit"
    case name  = "name"

    var localizedTitle: String {
        switch self {
        case .usage: return NSLocalizedString("Utilizzo", comment: "Sort by usage")
        case .limit: return NSLocalizedString("Limite", comment: "Sort by limit")
        case .name:  return NSLocalizedString("Nome", comment: "Sort by name")
        }
    }

    var defaultAscending: Bool {
        switch self {
        case .usage, .limit: return false
        case .name:          return true
        }
    }

    static var defaultKey: BudgetSortKey { .usage }
}

enum GoalSortKey: String, SortOptionKey {
    case deadline = "deadline"
    case progress = "progress"
    case target   = "target"
    case name     = "name"

    var localizedTitle: String {
        switch self {
        case .deadline: return NSLocalizedString("Scadenza", comment: "Sort by deadline")
        case .progress: return NSLocalizedString("Progresso", comment: "Sort by progress")
        case .target:   return NSLocalizedString("Importo", comment: "Sort by target amount")
        case .name:     return NSLocalizedString("Nome", comment: "Sort by name")
        }
    }

    var defaultAscending: Bool {
        switch self {
        case .deadline, .name:  return true
        case .progress, .target: return false
        }
    }

    static var defaultKey: GoalSortKey { .deadline }
}

// MARK: - Funzioni pure di ordinamento

enum ListSorting {
    static func sortTransactions(_ items: [Transaction], by spec: SortSpec<MovementSortKey>) -> [Transaction] {
        items.sorted { lhs, rhs in
            let cmp: ComparisonResult
            switch spec.key {
            case .date:
                let c = lhs.date.compare(rhs.date)
                cmp = c != .orderedSame ? c : lhs.createdAt.compare(rhs.createdAt)
            case .amount:
                cmp = compareDecimal(lhs.amount, rhs.amount)
            case .name:
                cmp = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            case .category:
                let lc = NSLocalizedString(lhs.category, comment: "")
                let rc = NSLocalizedString(rhs.category, comment: "")
                let c = lc.localizedCaseInsensitiveCompare(rc)
                cmp = c != .orderedSame ? c : lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            }
            if cmp != .orderedSame {
                return spec.ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            }
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    static func sortMovementItems(_ items: [MovementListItem], by spec: SortSpec<MovementSortKey>) -> [MovementListItem] {
        items.sorted { lhs, rhs in
            let cmp: ComparisonResult
            switch spec.key {
            case .date:
                let c = lhs.date.compare(rhs.date)
                cmp = c != .orderedSame ? c : lhs.createdAt.compare(rhs.createdAt)
            case .amount:
                cmp = compareDecimal(lhs.amount, rhs.amount)
            case .name:
                cmp = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            case .category:
                let lc = NSLocalizedString(lhs.category, comment: "")
                let rc = NSLocalizedString(rhs.category, comment: "")
                let c = lc.localizedCaseInsensitiveCompare(rc)
                cmp = c != .orderedSame ? c : lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            }
            if cmp != .orderedSame {
                return spec.ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            }
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            return lhs.rawID.uuidString < rhs.rawID.uuidString
        }
    }

    static func sortDayGroups(_ groups: [MovementDayGroup], ascending: Bool) -> [MovementDayGroup] {
        let sortedDays = groups.sorted { ascending ? ($0.day < $1.day) : ($0.day > $1.day) }
        return sortedDays.map { g in
            let sortedItems = g.items.sorted { lhs, rhs in
                if lhs.date != rhs.date { return ascending ? (lhs.date < rhs.date) : (lhs.date > rhs.date) }
                if lhs.createdAt != rhs.createdAt { return ascending ? (lhs.createdAt < rhs.createdAt) : (lhs.createdAt > rhs.createdAt) }
                return lhs.rawID.uuidString < rhs.rawID.uuidString
            }
            return MovementDayGroup(day: g.day, items: sortedItems)
        }
    }

    static func sortBudgets(
        _ items: [Budget],
        spentMap: [PersistentIdentifier: Decimal],
        by spec: SortSpec<BudgetSortKey>
    ) -> [Budget] {
        items.sorted { lhs, rhs in
            let cmp: ComparisonResult
            switch spec.key {
            case .usage:
                let lu = budgetUsageRatio(lhs, spent: spentMap[lhs.id] ?? 0)
                let ru = budgetUsageRatio(rhs, spent: spentMap[rhs.id] ?? 0)
                cmp = compareDecimal(lu, ru)
            case .limit:
                cmp = compareDecimal(lhs.monthlyLimit, rhs.monthlyLimit)
            case .name:
                cmp = budgetDisplayName(lhs).localizedCaseInsensitiveCompare(budgetDisplayName(rhs))
            }
            if cmp != .orderedSame {
                return spec.ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            }
            return budgetDisplayName(lhs).localizedCaseInsensitiveCompare(budgetDisplayName(rhs)) == .orderedAscending
        }
    }

    static func sortGoals(_ items: [Goal], by spec: SortSpec<GoalSortKey>) -> [Goal] {
        items.sorted { lhs, rhs in
            let cmp: ComparisonResult
            switch spec.key {
            case .deadline:
                switch (lhs.deadline, rhs.deadline) {
                case let (l?, r?): cmp = l.compare(r)
                case (_?, nil):    return true
                case (nil, _?):    return false
                case (nil, nil):   cmp = .orderedSame
                }
            case .progress:
                if lhs.progress < rhs.progress { cmp = .orderedAscending }
                else if lhs.progress > rhs.progress { cmp = .orderedDescending }
                else { cmp = .orderedSame }
            case .target:
                cmp = compareDecimal(lhs.targetAmount, rhs.targetAmount)
            case .name:
                cmp = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            }
            if cmp != .orderedSame {
                return spec.ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static func budgetUsageRatio(_ b: Budget, spent: Decimal) -> Decimal {
        guard b.monthlyLimit > 0 else { return 0 }
        return spent / b.monthlyLimit
    }

    private static func budgetDisplayName(_ b: Budget) -> String {
        if b.category == "Tutti" {
            return b.account?.name ?? NSLocalizedString("Tutti", comment: "")
        }
        return b.category.split(separator: ",")
            .map { NSLocalizedString(String($0), comment: "") }
            .joined(separator: " + ")
    }

    private static func compareDecimal(_ a: Decimal, _ b: Decimal) -> ComparisonResult {
        if a < b { return .orderedAscending }
        if a > b { return .orderedDescending }
        return .orderedSame
    }
}

// MARK: - Componente UI compatto stile menu mesi

struct SortMenuButton<Key: SortOptionKey>: View {
    @Binding var spec: SortSpec<Key>
    var minHeight: CGFloat = 32
    var accessibilityId: String = "btn_sortMenu"

    var body: some View {
        Menu {
            ForEach(Array(Key.allCases), id: \.self) { option in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        spec.select(option)
                    }
                } label: {
                    HStack {
                        Text(option.localizedTitle)
                        if spec.key == option {
                            Image(systemName: spec.ascending ? "arrow.up" : "arrow.down")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(spec.key.localizedTitle)
                    .lineLimit(1)
                Image(systemName: spec.ascending ? "arrow.up" : "arrow.down")
                    .scaledFont(size: 10, weight: .semibold)
            }
            .font(DS.Typo.secondary)
            .fontWeight(spec.isDefault ? .regular : .semibold)
            .foregroundStyle(spec.isDefault ? DS.ink : DS.accent)
            .padding(.horizontal, 11)
            .frame(minHeight: minHeight)
            .background(spec.isDefault ? Color.clear : DS.accentSoft)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        spec.isDefault ? DS.filterBorder : Color.clear,
                        style: StrokeStyle(lineWidth: 1, dash: [3, 3])
                    )
            )
        }
        .accessibilityIdentifier(accessibilityId)
        .accessibilityLabel(Text("\(NSLocalizedString("Ordina", comment: "Sort")): \(spec.key.localizedTitle), \(NSLocalizedString(spec.ascending ? "Ordine crescente" : "Ordine decrescente", comment: "Sort direction"))"))
    }
}
