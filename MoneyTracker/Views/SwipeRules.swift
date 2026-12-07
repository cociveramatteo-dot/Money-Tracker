import SwiftUI

/// Lato dello swipe di una riga (coerente con Android SwipeRules.kt e SwiftUI HorizontalEdge).
enum SwipeEdge: Equatable {
    /// Swipe verso destra (leading): azioni principali non distruttive.
    case leading
    /// Swipe verso sinistra (trailing): azioni distruttive (Elimina).
    case trailing

    var horizontalEdge: HorizontalEdge {
        switch self {
        case .leading:  return .leading
        case .trailing: return .trailing
        }
    }
}

/// Ruolo cromatico adattivo dell'azione di swipe.
enum SwipeTone: Equatable {
    case accent
    case smoke
    case planned
    case danger

    var tintColor: Color {
        switch self {
        case .accent:  return DS.accent
        case .smoke:   return DS.smoke
        case .planned: return DS.planned
        case .danger:  return .red
        }
    }
}

/// Azioni di swipe dei movimenti (§4.2 + S-80).
enum MovementSwipeAction: Equatable {
    case confirm
    case markPlanned
    case markForReimbursement
    case delete
}

/// Azioni di swipe dei conti (S-91u, uniformate ai Movimenti).
enum AccountSwipeAction: Equatable {
    case delete
}

/// Descrizione pura di una singola azione di swipe.
struct SwipeDescriptor<Action: Equatable>: Equatable {
    let action: Action
    let edge: SwipeEdge
    let allowsFullSwipe: Bool
    let systemImage: String
    let tone: SwipeTone
}

/// Specifica completa degli swipe di una riga, ordinata per lato.
struct RowSwipeSpec<Action: Equatable>: Equatable {
    let leading: [SwipeDescriptor<Action>]
    let trailing: [SwipeDescriptor<Action>]
}

/// Regole centrali di swipe per Movimenti e Conti (parità con Android SwipeRules.kt, S-91u).
enum SwipeRules {
    static let primaryEdge: SwipeEdge = .leading
    static let deleteEdge: SwipeEdge = .trailing
    static let deleteAllowsFullSwipe = false
    static let deleteSystemImage = "trash"
    static let deleteTone: SwipeTone = .danger

    /// Swipe a destra (Conferma / Pianificato) per voci fisse, non ancora fatte, o fatte con data futura.
    static func canToggleDone(isFixed: Bool, isDone: Bool, isFutureDate: Bool = false) -> Bool {
        isFixed || !isDone || isFutureDate
    }

    /// Specifica di swipe per una riga di Movimenti (invariata).
    static func movementSpec(
        canToggleDone: Bool,
        isDone: Bool,
        canMarkForReimbursement: Bool
    ) -> RowSwipeSpec<MovementSwipeAction> {
        var leading: [SwipeDescriptor<MovementSwipeAction>] = []
        if canToggleDone {
            if isDone {
                leading.append(SwipeDescriptor(
                    action: .markPlanned,
                    edge: primaryEdge,
                    allowsFullSwipe: true,
                    systemImage: "clock",
                    tone: .smoke
                ))
            } else {
                leading.append(SwipeDescriptor(
                    action: .confirm,
                    edge: primaryEdge,
                    allowsFullSwipe: true,
                    systemImage: "checkmark.circle.fill",
                    tone: .accent
                ))
            }
        }
        if canMarkForReimbursement {
            leading.append(SwipeDescriptor(
                action: .markForReimbursement,
                edge: primaryEdge,
                allowsFullSwipe: true,
                systemImage: "person.2.fill",
                tone: .planned
            ))
        }
        let trailing = [
            SwipeDescriptor(
                action: MovementSwipeAction.delete,
                edge: deleteEdge,
                allowsFullSwipe: deleteAllowsFullSwipe,
                systemImage: deleteSystemImage,
                tone: deleteTone
            ),
        ]
        return RowSwipeSpec(leading: leading, trailing: trailing)
    }

    /// Specifica di swipe per una riga di Conti (S-91u):
    /// stessa direzione, colore e conferma di Movimenti (trailing = Elimina senza full swipe distruttivo;
    /// nessun leading swipe perché Modifica è sul tap e Archivia/Escludi nel menu contestuale).
    /// I conti archiviati non espongono swipe (azioni nel menu contestuale).
    static func accountSpec(isArchived: Bool) -> RowSwipeSpec<AccountSwipeAction> {
        let trailing: [SwipeDescriptor<AccountSwipeAction>] = isArchived ? [] : [
            SwipeDescriptor(
                action: .delete,
                edge: deleteEdge,
                allowsFullSwipe: deleteAllowsFullSwipe,
                systemImage: deleteSystemImage,
                tone: deleteTone
            ),
        ]
        return RowSwipeSpec(leading: [], trailing: trailing)
    }
}
