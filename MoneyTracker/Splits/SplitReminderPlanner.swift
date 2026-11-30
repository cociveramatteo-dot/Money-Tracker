import Foundation

/// Promemoria locale per un credito aperto (progetto S-80 §6.7). Valore puro, senza UserNotifications.
nonisolated struct SplitReminderRequest: Equatable, Hashable, Sendable {
    let identifier: String
    let splitId: UUID
    let fireDate: Date
    let title: String
    let body: String
}

/// Dati della spesa necessari al promemoria (nessun nome di persona: §13, dati di terzi).
nonisolated struct SplitReminderExpenseInfo: Equatable, Hashable, Sendable {
    let id: UUID
    let name: String
    let date: Date
}

/// Calcolo puro dei promemoria dei crediti aperti (§6.7, §6.8):
/// una notifica per credito valido e aperto, alla data `max(createdAt, data spesa) + X giorni` alle 10:00.
/// Crediti saldati, archiviati, non validi, orfani o con data già passata non hanno promemoria:
/// applicando il nuovo piano il vecchio promemoria viene annullato.
nonisolated enum SplitReminderPlanner {
    static let identifierPrefix = "split-"
    /// Scelte ammesse in Impostazioni (Q3): 0 = Spento.
    static let allowedDays: [Int] = [7, 14, 30]
    static let fireHour = 10
    /// Tetto dei promemoria programmati (S-80s): iOS conserva solo 64 notifiche locali in attesa per app;
    /// con centinaia di crediti aperti le altre notifiche dell'app (budget, fisse, obiettivi) verrebbero scartate.
    /// Si programmano solo i più vicini; gli altri entrano nel piano man mano che questi scattano.
    static let maxScheduled = 20

    static func identifier(for splitId: UUID) -> String {
        identifierPrefix + splitId.uuidString.lowercased()
    }

    static func isValidReminderDays(_ days: Int) -> Bool {
        allowedDays.contains(days)
    }

    /// Data del promemoria: inizio del giorno di `max(createdAt, expenseDate)` + `days`, alle 10:00 locali.
    static func fireDate(
        splitCreatedAt: Date,
        expenseDate: Date,
        days: Int,
        calendar: Calendar = .current
    ) -> Date? {
        guard isValidReminderDays(days) else { return nil }
        let anchor = calendar.startOfDay(for: max(splitCreatedAt, expenseDate))
        guard let day = calendar.date(byAdding: .day, value: days, to: anchor) else { return nil }
        return calendar.date(bySettingHour: fireHour, minute: 0, second: 0, of: day)
    }

    /// Piano completo dei promemoria, ordinato per data e poi identificatore (deterministico).
    /// - Parameters:
    ///   - splitCreatedAt: `createdAt` di ogni split (non presente in `SplitResult`).
    ///   - hideAmounts: con «oscura importi» acceso il testo non contiene importi.
    ///   - money: formattatore della valuta corrente (usato solo se `hideAmounts == false`).
    static func plan(
        index: SplitIndex,
        splitCreatedAt: [UUID: Date],
        expenses: [UUID: SplitReminderExpenseInfo],
        reminderDays: Int,
        hideAmounts: Bool,
        now: Date,
        calendar: Calendar = .current,
        money: (Decimal) -> String
    ) -> [SplitReminderRequest] {
        guard isValidReminderDays(reminderDays), !index.primarySplitIdByExpenseId.isEmpty else { return [] }

        var requests: [SplitReminderRequest] = []
        for (expenseId, splitId) in index.primarySplitIdByExpenseId {
            guard let result = index.resultsBySplitId[splitId],
                  result.isValid,
                  result.status == .open,
                  result.openCredit > 0,
                  let expense = expenses[expenseId],
                  let createdAt = splitCreatedAt[splitId],
                  let fire = fireDate(splitCreatedAt: createdAt, expenseDate: expense.date, days: reminderDays, calendar: calendar),
                  fire > now else { continue }

            let title = NSLocalizedString("split_reminder_title", comment: "Open credit reminder title")
            let body = hideAmounts
                ? String(format: NSLocalizedString("split_reminder_body_hidden", comment: "Open credit reminder without amount"), expense.name)
                : String(format: NSLocalizedString("split_reminder_body", comment: "Open credit reminder with amount"), expense.name, money(result.openCredit))
            requests.append(SplitReminderRequest(
                identifier: identifier(for: splitId),
                splitId: splitId,
                fireDate: fire,
                title: title,
                body: body
            ))
        }
        let sorted = requests.sorted { lhs, rhs in
            if lhs.fireDate != rhs.fireDate { return lhs.fireDate < rhs.fireDate }
            return lhs.identifier < rhs.identifier
        }
        return Array(sorted.prefix(maxScheduled))
    }
}
