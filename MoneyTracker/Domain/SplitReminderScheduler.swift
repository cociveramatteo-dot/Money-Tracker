import Foundation
import OSLog
import UserNotifications

private nonisolated let splitReminderLog = Logger(subsystem: Bundle.main.bundleIdentifier ?? "MoneyTracker", category: "split-reminders")

/// Centro notifiche minimo usato dai promemoria crediti: permette di testare programmazione e annullo
/// senza toccare `UNUserNotificationCenter` (progetto S-80 §6.7, §14.2).
@MainActor
protocol SplitReminderNotificationCenter: AnyObject {
    func pendingIdentifiers() async -> [String]
    func removePending(identifiers: [String])
    func add(identifier: String, title: String, body: String, fireComponents: DateComponents) async throws
}

/// Implementazione di produzione su `UNUserNotificationCenter`.
@MainActor
final class SystemSplitReminderCenter: SplitReminderNotificationCenter {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func pendingIdentifiers() async -> [String] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[String], Never>) in
            center.getPendingNotificationRequests { requests in
                continuation.resume(returning: requests.map(\.identifier))
            }
        }
    }

    func removePending(identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func add(identifier: String, title: String, body: String, fireComponents: DateComponents) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: fireComponents, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            center.add(request) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}

/// Applica il piano dei promemoria crediti (§6.7): annulla tutti i promemoria `split-` non più previsti
/// (credito chiuso, archiviato, eliminato, impostazione spenta) e programma quelli del piano.
/// Additivo: non tocca le altre notifiche dell'app (budget, fisse, obiettivi, saldo, report).
@MainActor
final class SplitReminderScheduler {
    static let shared = SplitReminderScheduler(center: SystemSplitReminderCenter())

    private let center: SplitReminderNotificationCenter
    private var lastApplied: [SplitReminderRequest]?
    /// S-80s: le applicazioni vanno in fila. Due `apply` sovrapposti (cambio dati ravvicinato) leggevano
    /// entrambi i promemoria in attesa prima delle aggiunte dell'altro e potevano lasciare un promemoria
    /// di un credito già chiuso.
    private var tail: Task<Void, Never>?

    init(center: SplitReminderNotificationCenter) {
        self.center = center
    }

    /// Idempotente: se il piano è identico all'ultimo applicato non fa nulla (nessuna chiamata al sistema).
    func apply(_ plan: [SplitReminderRequest], calendar: Calendar = .current) async {
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            await self.applyNow(plan, calendar: calendar)
        }
        tail = task
        await task.value
    }

    private func applyNow(_ plan: [SplitReminderRequest], calendar: Calendar) async {
        if lastApplied == plan { return }
        lastApplied = plan

        let pending = await center.pendingIdentifiers()
            .filter { $0.hasPrefix(SplitReminderPlanner.identifierPrefix) }
        // Rimuove anche quelli che verranno riprogrammati: testo e data possono essere cambiati.
        center.removePending(identifiers: pending)

        var failures = 0
        for request in plan {
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: request.fireDate)
            do {
                try await center.add(
                    identifier: request.identifier,
                    title: request.title,
                    body: request.body,
                    fireComponents: components
                )
            } catch {
                failures += 1
            }
        }
        if failures > 0 {
            // Il prossimo cambio di dati (o il prossimo avvio) riprova.
            lastApplied = nil
            splitReminderLog.error("split reminders: \(failures, privacy: .public) of \(plan.count, privacy: .public) failed")
        } else {
            splitReminderLog.debug("split reminders scheduled: \(plan.count, privacy: .public), removed: \(pending.count, privacy: .public)")
        }
    }
}
