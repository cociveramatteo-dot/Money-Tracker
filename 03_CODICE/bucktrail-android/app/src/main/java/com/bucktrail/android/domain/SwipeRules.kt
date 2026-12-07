package com.bucktrail.android.domain

/** Lato dello swipe di una riga (coerente con SwiftUI HorizontalEdge e Material SwipeToDismissBoxValue). */
enum class SwipeEdge {
    /** Swipe verso destra (StartToEnd / leading): azioni principali non distruttive. */
    LEADING,
    /** Swipe verso sinistra (EndToStart / trailing): azioni distruttive (Elimina). */
    TRAILING,
}

/** Ruolo cromatico adattivo dell'azione di swipe (mappato sui token Bt.colors nella UI). */
enum class SwipeTone { ACCENT, SMOKE, PLANNED, DANGER }

/** Azioni di swipe dei movimenti (§4.2 + S-80). */
enum class MovementSwipeAction { CONFIRM, MARK_PLANNED, MARK_FOR_REIMBURSEMENT, DELETE }

/** Azioni di swipe dei conti (S-91u, uniformate ai Movimenti). */
enum class AccountSwipeAction { DELETE }

/** Descrizione pura di una singola azione di swipe. */
data class SwipeDescriptor<T>(
    val action: T,
    val edge: SwipeEdge,
    val allowsFullSwipe: Boolean,
    val iconName: String,
    val tone: SwipeTone,
)

/** Specifica completa degli swipe di una riga, ordinata per lato. */
data class RowSwipeSpec<T>(
    val leading: List<SwipeDescriptor<T>>,
    val trailing: List<SwipeDescriptor<T>>,
)

/** Regole centrali di swipe per Movimenti e Conti (§4.2, S-91u). */
object SwipeRules {
    val primaryEdge: SwipeEdge = SwipeEdge.LEADING
    val deleteEdge: SwipeEdge = SwipeEdge.TRAILING
    const val deleteAllowsFullSwipe: Boolean = false
    const val deleteIconName: String = "trash"
    val deleteTone: SwipeTone = SwipeTone.DANGER

    /** Swipe a destra (Conferma / Pianificato) per voci fisse, non ancora fatte, o fatte con data futura. */
    fun canToggleDone(isFixed: Boolean, isDone: Boolean, isFutureDate: Boolean = false): Boolean =
        isFixed || !isDone || isFutureDate

    /** Specifica di swipe per una riga di Movimenti (invariata). */
    fun movementSpec(
        canToggleDone: Boolean,
        isDone: Boolean,
        canMarkForReimbursement: Boolean,
    ): RowSwipeSpec<MovementSwipeAction> {
        val leading = buildList {
            if (canToggleDone) {
                if (isDone) {
                    add(
                        SwipeDescriptor(
                            action = MovementSwipeAction.MARK_PLANNED,
                            edge = primaryEdge,
                            allowsFullSwipe = true,
                            iconName = "clock",
                            tone = SwipeTone.SMOKE,
                        ),
                    )
                } else {
                    add(
                        SwipeDescriptor(
                            action = MovementSwipeAction.CONFIRM,
                            edge = primaryEdge,
                            allowsFullSwipe = true,
                            iconName = "checkmark.circle.fill",
                            tone = SwipeTone.ACCENT,
                        ),
                    )
                }
            }
            if (canMarkForReimbursement) {
                add(
                    SwipeDescriptor(
                        action = MovementSwipeAction.MARK_FOR_REIMBURSEMENT,
                        edge = primaryEdge,
                        allowsFullSwipe = true,
                        iconName = "person.2.fill",
                        tone = SwipeTone.PLANNED,
                    ),
                )
            }
        }
        val trailing = listOf(
            SwipeDescriptor(
                action = MovementSwipeAction.DELETE,
                edge = deleteEdge,
                allowsFullSwipe = deleteAllowsFullSwipe,
                iconName = deleteIconName,
                tone = deleteTone,
            ),
        )
        return RowSwipeSpec(leading = leading, trailing = trailing)
    }

    /**
     * Specifica di swipe per una riga di Conti (S-91u):
     * stessa direzione, colore e conferma di Movimenti (trailing = Elimina senza full swipe distruttivo;
     * nessun leading swipe perché Modifica è sul tap e Archivia/Escludi nel menu contestuale).
     * I conti archiviati non espongono swipe (azioni nel menu contestuale).
     */
    fun accountSpec(isArchived: Boolean): RowSwipeSpec<AccountSwipeAction> {
        val trailing = if (isArchived) {
            emptyList()
        } else {
            listOf(
                SwipeDescriptor(
                    action = AccountSwipeAction.DELETE,
                    edge = deleteEdge,
                    allowsFullSwipe = deleteAllowsFullSwipe,
                    iconName = deleteIconName,
                    tone = deleteTone,
                ),
            )
        }
        return RowSwipeSpec(leading = emptyList(), trailing = trailing)
    }
}
