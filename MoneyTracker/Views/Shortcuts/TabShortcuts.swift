import Observation
import SwiftUI

/// Le scorciatoie che si aprono tenendo premuta un'icona della barra.
enum TabShortcut: String, CaseIterable, Identifiable {
    case whatIf, fixedExpenses, fixedIncome
    case search, toConfirm, reimburse
    case newBudget, newGoal, budgetHistory
    case newAccount, transfer

    var id: String { rawValue }

    static func list(for tab: Int) -> [TabShortcut] {
        switch tab {
        case 0: return [.whatIf, .fixedExpenses, .fixedIncome]
        case 1: return [.search, .toConfirm, .reimburse]
        case 3: return [.newBudget, .newGoal, .budgetHistory]
        case 4: return [.newAccount, .transfer]
        default: return []
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .whatIf:        return "E se?"
        case .fixedExpenses: return "Spese fisse del mese"
        case .fixedIncome:   return "Entrate fisse del mese"
        case .search:        return "Cerca"
        case .toConfirm:     return "Da confermare"
        case .reimburse:     return "Da rimborsare"
        case .newBudget:     return "Crea budget"
        case .newGoal:       return "Crea obiettivo"
        case .budgetHistory: return "Storico Budget"
        case .newAccount:    return "Nuovo conto"
        case .transfer:      return "Trasferimento tra conti"
        }
    }

    var symbol: String {
        switch self {
        case .whatIf:        return "plus.forwardslash.minus"
        case .fixedExpenses: return "arrow.up.right"
        case .fixedIncome:   return "arrow.down.left"
        case .search:        return "magnifyingglass"
        case .toConfirm:     return "clock"
        case .reimburse:     return "person.2"
        case .newBudget:     return "gauge.with.dots.needle.33percent"
        case .newGoal:       return "flag"
        case .budgetHistory: return "clock.arrow.circlepath"
        case .newAccount:    return "creditcard"
        case .transfer:      return "arrow.left.arrow.right"
        }
    }
}

/// Scorciatoie che deve eseguire la schermata di destinazione (stato suo: foglio, filtro, ricerca).
@MainActor
@Observable
final class ShortcutRouter {
    static let shared = ShortcutRouter()
    var pending: TabShortcut? = nil

    /// Consegna la richiesta una volta sola, se è fra quelle della schermata.
    func take(_ accepted: Set<TabShortcut>) -> TabShortcut? {
        guard let value = pending, accepted.contains(value) else { return nil }
        pending = nil
        return value
    }
}
