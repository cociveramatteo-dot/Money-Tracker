import Foundation
import UserNotifications
import SwiftData
import OSLog

// MARK: - SystemNotificationManager

// nonisolated: letto dai completion handler di UNUserNotificationCenter.add(...), che
// girano su una coda di sistema arbitraria, non sul main actor.
private nonisolated let notifLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "MoneyTracker", category: "notifications")

/// Implementazione di produzione di `NotificationScheduling`, basata su
/// `UNUserNotificationCenter`. Vedi Domain/NotificationScheduling.swift per il contratto
/// e la motivazione dell'estrazione a protocollo (DI/testabilità).
@MainActor
final class SystemNotificationManager: NotificationScheduling {
    static let shared: NotificationScheduling = SystemNotificationManager()
    private init() {}

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: "notificationsEnabled")
    }

    // MARK: - Permesso

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
            DispatchQueue.main.async {
                if granted {
                    UserDefaults.standard.set(true, forKey: "notificationsEnabled")
                }
            }
        }
    }

    func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    // MARK: - Budget warning (>80%)

    struct BudgetAlert: Equatable {
        let budgetId: UUID
        let label: String
        let spent: Decimal
        let limit: Decimal
        let pct: Decimal
    }

    /// Calcola i budget del mese che hanno raggiunto o superato l'80% usando `SplitIndex.statsAmount` (S-80g, caso 53).
    /// Se non ci sono split, non legge `SplitPayment` né l'intero storico movimenti (`SplitIndex.empty`, zero overhead).
    static func budgetAlerts(
        context: ModelContext,
        forMonth date: Date = Date(),
        currencyCode: String = UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
    ) -> [BudgetAlert] {
        let cal   = Calendar.current
        let month = cal.component(.month, from: date)
        let year  = cal.component(.year, from: date)

        let budgets = (try? context.fetch(
            FetchDescriptor<Budget>(
                predicate: #Predicate { $0.month == month && $0.year == year }
            )
        )) ?? []
        guard !budgets.isEmpty else { return [] }

        let startOfMonth = cal.dateInterval(of: .month, for: date)?.start ?? date
        let startOfNext  = cal.date(byAdding: .month, value: 1, to: startOfMonth) ?? date
        let outflows = ((try? context.fetch(
            FetchDescriptor<Transaction>(predicate: #Predicate { t in
                t.isDone && t.date >= startOfMonth && t.date < startOfNext
                && !t.isTransfer    // i trasferimenti non contano come spesa nel budget
            })
        )) ?? []).filter { $0.transactionType == .uscita }

        let splits = (try? context.fetch(FetchDescriptor<Split>())) ?? []
        let splitIndex: SplitIndex
        if splits.isEmpty {
            splitIndex = .empty
        } else {
            // I rimborsi possono cadere in un mese diverso dalla spesa: serve lo storico movimenti per A3.
            let payments = (try? context.fetch(FetchDescriptor<SplitPayment>())) ?? []
            let allTransactions = (try? context.fetch(FetchDescriptor<Transaction>())) ?? []
            splitIndex = SplitSnapshotAdapter.buildIndex(
                splits: splits,
                payments: payments,
                transactions: allTransactions,
                currencyCode: currencyCode
            )
        }

        var alerts: [BudgetAlert] = []
        for budget in budgets {
            let spent = SplitConsumers.budgetSpent(for: budget, outflows: outflows, splitIndex: splitIndex)
            let pct: Decimal = budget.monthlyLimit > 0 ? spent / budget.monthlyLimit : 0
            guard pct >= 0.8 else { continue }

            let catLabel: String = {
                if budget.category == "Tutti" { return budget.account?.name ?? "Budget" }
                return budget.category.split(separator: ",")
                    .map { NSLocalizedString(String($0), comment: "") }
                    .joined(separator: " + ")
            }()

            alerts.append(BudgetAlert(
                budgetId: budget.id,
                label: catLabel,
                spent: spent,
                limit: budget.monthlyLimit,
                pct: pct
            ))
        }
        return alerts
    }

    /// Controlla tutti i budget del mese e schedula una notifica per quelli >=80%. Da chiamare dopo aver salvato una transazione.
    func checkBudgets(context: ModelContext, forMonth date: Date = Date()) {
        guard isEnabled else { return }

        for alert in Self.budgetAlerts(context: context, forMonth: date) {
            // pct alimenta solo il testo della notifica → conversione a Double isolata qui,
            // il calcolo finanziario sopra resta in Decimal.
            scheduleBudgetWarning(name: alert.label, pct: alert.pct.asDouble, id: alert.budgetId.uuidString)
        }
    }

    private func scheduleBudgetWarning(name: String, pct: Double, id: String) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: ["budget_\(id)"])

        let content        = UNMutableNotificationContent()
        content.sound      = .default
        if pct >= 1.0 {
            content.title  = NSLocalizedString("Budget sforato", comment: "Budget exceeded title")
            content.body   = String(format: NSLocalizedString("Hai superato il limite per \"%@\"", comment: "Budget exceeded body"), name)
        } else {
            content.title  = NSLocalizedString("Budget quasi esaurito", comment: "Budget near limit title")
            content.body   = String(format: NSLocalizedString("\"%@\" — %d%% utilizzato", comment: "Budget near limit body"), name, Int(pct * 100))
        }

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let request = UNNotificationRequest(identifier: "budget_\(id)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { notifLog.error("budget schedule failed: \(error, privacy: .public)") }
            else         { notifLog.debug("budget warning scheduled id=budget_\(id, privacy: .private)") }
        }
    }

    // MARK: - Promemoria inizio mese (1° del mese alle 9:00, S-93)

    /// Riepilogo puro delle spese in programma nel mese della prossima consegna (S-93).
    struct MonthlyStartSummary: Equatable, Sendable {
        let targetFireDate: Date
        let targetMonthStart: Date
        let count: Int
        let firstExpenseName: String
        let firstExpenseDate: Date
    }

    /// Prossimo 1° del mese alle 09:00 strettamente successivo a `now`.
    nonisolated static func nextFirstOfMonthAtNine(after now: Date, calendar: Calendar = .current) -> Date {
        var comps = calendar.dateComponents([.year, .month], from: now)
        comps.day = 1
        comps.hour = 9
        comps.minute = 0
        comps.second = 0
        if let thisMonth = calendar.date(from: comps), thisMonth > now {
            return thisMonth
        }
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: calendar.date(from: comps) ?? now) ?? now
        var nextComps = calendar.dateComponents([.year, .month], from: nextMonth)
        nextComps.day = 1
        nextComps.hour = 9
        nextComps.minute = 0
        nextComps.second = 0
        return calendar.date(from: nextComps) ?? nextMonth
    }

    /// Calcola conteggio e prima spesa del mese bersaglio (prossimo 1° del mese alle 09:00).
    /// Include spese reali non ancora pagate (esclusi trasferimenti) + occorrenze ricorrenti non ancora materializzate.
    /// Restituisce `nil` se nel mese bersaglio non ci sono spese in programma.
    /// `monthOffset` 0 = prossimo 1° del mese, 1 = quello dopo (notifica «mese +2», S-93).
    static func monthlyStartSummary(
        context: ModelContext,
        now: Date = Date(),
        calendar: Calendar = .current,
        monthOffset: Int = 0
    ) -> MonthlyStartSummary? {
        let firstFire = nextFirstOfMonthAtNine(after: now, calendar: calendar)
        guard let targetFire = calendar.date(byAdding: .month, value: monthOffset, to: firstFire) else { return nil }
        guard let monthInterval = calendar.dateInterval(of: .month, for: targetFire) else { return nil }
        let monthStart = monthInterval.start
        let nextMonthStart = monthInterval.end

        let monthTxs = (try? context.fetch(FetchDescriptor<Transaction>(
            predicate: #Predicate { $0.date >= monthStart && $0.date < nextMonthStart }
        ))) ?? []

        // Qualunque movimento già materializzato nel mese (anche già segnato pagato)
        // evita di conteggiare due volte la stessa occorrenza ricorrente.
        let materializedIDs = Set(monthTxs.map(\.id))

        var planned: [(name: String, date: Date)] = monthTxs.compactMap { tx in
            guard !tx.isDone, !tx.isTransfer, tx.transactionType == .uscita else { return nil }
            return (name: tx.name, date: tx.date)
        }

        let rules = (try? context.fetch(FetchDescriptor<RecurringRule>())) ?? []
        if !rules.isEmpty {
            let calc = RecurrenceCalculator(timeZone: calendar.timeZone)
            for rule in rules where rule.type == TransactionType.uscita.rawValue {
                let snap = RecurringSeriesEditor.snapshot(rule)
                for occ in calc.occurrences(rule: snap, in: monthInterval) {
                    if !materializedIDs.contains(occ.id) {
                        planned.append((name: occ.name, date: occ.date))
                    }
                }
            }
        }

        guard !planned.isEmpty else { return nil }
        planned.sort { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        let first = planned[0]
        return MonthlyStartSummary(
            targetFireDate: targetFire,
            targetMonthStart: monthStart,
            count: planned.count,
            firstExpenseName: first.name,
            firstExpenseDate: first.date
        )
    }

    /// Costruisce titolo e corpo localizzati del messaggio del 1° del mese (S-93).
    nonisolated static func monthlyStartContent(
        summary: MonthlyStartSummary,
        locale: Locale = .current,
        bundle: Bundle = .main
    ) -> (title: String, body: String) {
        let monthFormatter = DateFormatter()
        monthFormatter.locale = locale
        monthFormatter.dateFormat = "LLLL"
        let rawMonth = monthFormatter.string(from: summary.targetMonthStart)
        let monthName = rawMonth.prefix(1).uppercased(with: locale) + rawMonth.dropFirst()

        let dayFormatter = DateFormatter()
        dayFormatter.locale = locale
        dayFormatter.setLocalizedDateFormatFromTemplate("dMMMM")
        let firstDateStr = dayFormatter.string(from: summary.firstExpenseDate)

        let titleTemplate = NSLocalizedString("notif_month_start_title", bundle: bundle, comment: "Monthly start notification title")
        let title = String(format: titleTemplate, locale: locale, monthName)

        let body: String
        if summary.count == 1 {
            let tmpl = NSLocalizedString("notif_month_start_body_one", bundle: bundle, comment: "Monthly start body singular")
            body = String(format: tmpl, locale: locale, summary.firstExpenseName, firstDateStr)
        } else {
            let tmpl = NSLocalizedString("notif_month_start_body_many", bundle: bundle, comment: "Monthly start body plural")
            body = String(format: tmpl, locale: locale, summary.count, summary.firstExpenseName, firstDateStr)
        }
        return (title, body)
    }

    /// Identificatori delle due notifiche di inizio mese: prossimo mese e quello dopo (S-93).
    /// La seconda evita che il promemoria sparisca se l'utente non riapre l'app per due mesi.
    nonisolated static let monthlyStartIdentifiers = ["fixed_reminder", "fixed_reminder_m2"]

    /// Riepiloghi da programmare, uno per identificatore (mesi senza spese in programma esclusi).
    static func monthlyStartPlan(
        context: ModelContext,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [(identifier: String, summary: MonthlyStartSummary)] {
        monthlyStartIdentifiers.enumerated().compactMap { offset, identifier in
            monthlyStartSummary(context: context, now: now, calendar: calendar, monthOffset: offset)
                .map { (identifier: identifier, summary: $0) }
        }
    }

    /// Programma le notifiche del 1° dei prossimi due mesi con i dati reali di ciascun mese (S-93).
    /// Ogni riprogrammazione rimpiazza entrambe; se un mese non ha spese in programma la sua notifica non c'è.
    func scheduleFixedReminderIfNeeded(context: ModelContext) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: Self.monthlyStartIdentifiers)
        guard isEnabled else { return }

        for (identifier, summary) in Self.monthlyStartPlan(context: context) {
            let (title, body) = Self.monthlyStartContent(summary: summary)
            let content   = UNMutableNotificationContent()
            content.title = title
            content.body  = body
            content.sound = .default

            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: summary.targetFireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            UNUserNotificationCenter.current().add(request) { error in
                if let error { notifLog.error("\(identifier, privacy: .public) schedule failed: \(error, privacy: .public)") }
                else         { notifLog.debug("\(identifier, privacy: .public) scheduled (count=\(summary.count, privacy: .private))") }
            }
        }
    }

    /// Overload legacy mantenuto per compatibilità del protocollo `NotificationScheduling`.
    func scheduleFixedReminder(pendingCount: Int) {
        guard isEnabled else { return }
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: Self.monthlyStartIdentifiers)
        guard pendingCount > 0 else { return }

        let fireDate = Self.nextFirstOfMonthAtNine(after: Date())
        let monthFormatter = DateFormatter()
        monthFormatter.locale = .current
        monthFormatter.dateFormat = "LLLL"
        let rawMonth = monthFormatter.string(from: fireDate)
        let monthName = rawMonth.prefix(1).uppercased(with: .current) + rawMonth.dropFirst()

        let content   = UNMutableNotificationContent()
        content.title = String(format: NSLocalizedString("notif_month_start_title", comment: ""), monthName)
        content.body  = pendingCount == 1
            ? NSLocalizedString("Hai 1 spesa fissa da segnare come pagata", comment: "Fixed expenses singular")
            : String(format: NSLocalizedString("Hai %d spese fisse da segnare come pagate", comment: "Fixed expenses plural"), pendingCount)
        content.sound = .default

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: "fixed_reminder", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { notifLog.error("fixed_reminder schedule failed: \(error, privacy: .public)") }
            else         { notifLog.debug("fixed_reminder scheduled (count=\(pendingCount, privacy: .private))") }
        }
    }

    // MARK: - Obiettivo in scadenza (7 giorni prima della deadline)

    func scheduleGoalDeadline(name: String, goalId: String, deadline: Date) {
        guard isEnabled else { return }

        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: ["goal_\(goalId)"])

        guard let reminderDate = Calendar.current.date(byAdding: .day, value: -7, to: deadline),
              reminderDate > Date() else { return }

        let content       = UNMutableNotificationContent()
        content.title     = NSLocalizedString("Obiettivo in scadenza", comment: "Goal deadline title")
        content.body      = String(format: NSLocalizedString("\"%@\" scade tra 7 giorni", comment: "Goal deadline body"), name)
        content.sound     = .default

        let comps  = Calendar.current.dateComponents([.year, .month, .day, .hour], from: reminderDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: "goal_\(goalId)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { notifLog.error("goal deadline schedule failed id=\(goalId, privacy: .private): \(error, privacy: .public)") }
            else         { notifLog.debug("goal deadline scheduled id=\(goalId, privacy: .private)") }
        }
    }

    func cancelGoalDeadline(goalId: String) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: ["goal_\(goalId)"])
    }

    // MARK: - Saldo sotto soglia

    /// Schedula una notifica se il saldo di un conto è sceso sotto la soglia impostata dall'utente.
    /// La soglia viene letta da UserDefaults keyed by "balanceThreshold_<accountId>", salvata come
    /// stringa (non come Double) per evitare qualunque conversione binaria sui dati finanziari.
    /// Chiamato dopo ogni salvataggio di transazione.
    func checkBalanceThreshold(accountId: String, accountName: String, currentBalance: Decimal) {
        guard isEnabled else { return }
        let key = "balanceThreshold_\(accountId)"
        guard let raw = UserDefaults.standard.string(forKey: key),
              let threshold = Decimal.parseAmount(raw), threshold > 0 else { return }

        let notifId = "balance_\(accountId)"
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [notifId])

        guard currentBalance < threshold else { return }

        let content   = UNMutableNotificationContent()
        content.title = NSLocalizedString("Saldo basso", comment: "Low balance notification title")
        content.body  = String(
            format: NSLocalizedString("Il conto \"%@\" è sceso sotto la soglia impostata.", comment: "Low balance body"),
            accountName
        )
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: notifId, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { notifLog.error("balance alert schedule failed id=\(notifId, privacy: .private): \(error, privacy: .public)") }
            else         { notifLog.debug("balance alert scheduled id=\(notifId, privacy: .private)") }
        }
    }

    // MARK: - Report mensile PDF (ogni 1° del mese alle 10:00)

    func scheduleMonthlyReportReminder(enabled: Bool) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: ["monthly_report"])
        guard enabled && isEnabled else { return }

        let content   = UNMutableNotificationContent()
        content.title = NSLocalizedString("Il tuo report mensile è pronto", comment: "Monthly report title")
        content.body  = NSLocalizedString("Apri Bucktrail per generare e condividere il PDF del mese scorso.", comment: "Monthly report body")
        content.sound = .default

        var comps     = DateComponents()
        comps.day     = 1
        comps.hour    = 10
        comps.minute  = 0

        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let request = UNNotificationRequest(identifier: "monthly_report", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { notifLog.error("monthly_report schedule failed: \(error, privacy: .public)") }
            else         { notifLog.debug("monthly_report reminder scheduled") }
        }
    }
}
