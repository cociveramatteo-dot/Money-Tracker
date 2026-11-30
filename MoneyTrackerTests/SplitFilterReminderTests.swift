import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

/// S-80k: filtro «Da rimborsare», «Segna come da rimborsare», promemoria crediti (programmazione e annullo).
@MainActor
@Suite("Split filtro e promemoria iOS (S-80k)", .serialized)
struct SplitFilterReminderTests {
    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome") ?? .current
        return cal
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV4.self)
        return try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        )
    }

    /// Dataset dei mockup S-80m: Cena 80/3 (Marco paga 30), Regalo Leo 75 (Luca), Treno saldato, Grigliata archiviata.
    @MainActor
    private struct Fixture {
        let cena: Transaction
        let regalo: Transaction
        let treno: Transaction
        let grigliata: Transaction
        let rimborsoMarco: Transaction
        let normale: Transaction
        let splits: [Split]
        let payments: [SplitPayment]
        let transactions: [Transaction]

        var index: SplitIndex {
            SplitSnapshotAdapter.buildIndex(splits: splits, payments: payments, transactions: transactions, currencyCode: "EUR")
        }

        var expenses: [UUID: SplitCreditExpenseInfo] {
            Dictionary(uniqueKeysWithValues: [cena, regalo, treno, grigliata].map {
                ($0.id, SplitCreditExpenseInfo(id: $0.id, name: $0.name, date: $0.date, createdAt: $0.createdAt))
            })
        }
    }

    private func makeFixture(context: ModelContext) -> Fixture {
        let cena = Transaction(name: "Cena pizzeria", amount: 80, type: .uscita, date: date(2026, 11, 28))
        let regalo = Transaction(name: "Regalo Leo", amount: 75, type: .uscita, date: date(2026, 11, 18))
        let treno = Transaction(name: "Biglietti treno", amount: 60, type: .uscita, date: date(2026, 11, 25))
        let grigliata = Transaction(name: "Spesa grigliata", amount: 45, type: .uscita, date: date(2026, 11, 24))
        let rimborsoMarco = Transaction(name: "Rimborso · Cena pizzeria · Marco", amount: 30, type: .entrata, date: date(2026, 11, 29))
        let normale = Transaction(name: "Caffè", amount: 2, type: .uscita, date: date(2026, 11, 27))
        [cena, regalo, treno, grigliata, rimborsoMarco, normale].forEach { context.insert($0) }

        let marco = SplitParticipant(name: "Marco", order: 0)
        let anna = SplitParticipant(name: "Anna", order: 1)
        let splitCena = Split(expenseTransactionId: cena.id, participants: [marco, anna], createdAt: date(2026, 11, 28))
        let luca = SplitParticipant(name: "Luca", order: 0)
        let splitRegalo = Split(expenseTransactionId: regalo.id, participants: [luca], createdAt: date(2026, 11, 18))
        let splitTreno = Split(
            expenseTransactionId: treno.id,
            participants: [SplitParticipant(name: "Sara", settledAt: date(2026, 11, 26), order: 0)],
            createdAt: date(2026, 11, 25)
        )
        let splitGrigliata = Split(
            expenseTransactionId: grigliata.id,
            participants: [SplitParticipant(name: "Paolo", order: 0)],
            archivedAt: date(2026, 11, 26),
            createdAt: date(2026, 11, 24)
        )
        let payMarco = SplitPayment(
            splitId: splitCena.id,
            participantId: marco.id,
            amount: 30,
            transactionId: rimborsoMarco.id,
            date: date(2026, 11, 29)
        )
        let splits = [splitCena, splitRegalo, splitTreno, splitGrigliata]
        splits.forEach { context.insert($0) }
        context.insert(payMarco)

        return Fixture(
            cena: cena, regalo: regalo, treno: treno, grigliata: grigliata,
            rimborsoMarco: rimborsoMarco, normale: normale,
            splits: splits, payments: [payMarco],
            transactions: [cena, regalo, treno, grigliata, rimborsoMarco, normale]
        )
    }

    // MARK: - Filtro «Da rimborsare»

    @Test("Filtro: segmenti Aperti/Saldati/Archiviati, ordine per data e totale coerente con la Home")
    func filterSegmentsOrderAndTotal() throws {
        let container = try makeContainer()
        let f = makeFixture(context: container.mainContext)
        let index = f.index

        let open = index.creditList(segment: .open, expenses: f.expenses)
        #expect(open.results.map(\.expenseTransactionId) == [f.cena.id, f.regalo.id])
        // Cena: Anna 26,66 aperti (Marco coperto). Regalo: Luca 37,50.
        #expect(open.openTotal == Decimal(string: "64.16"))
        #expect(open.count(.open) == 2)
        #expect(open.count(.settled) == 1)
        #expect(open.count(.archived) == 1)

        let settled = index.creditList(segment: .settled, expenses: f.expenses)
        #expect(settled.results.map(\.expenseTransactionId) == [f.treno.id])
        #expect(settled.openTotal == open.openTotal)

        let archived = index.creditList(segment: .archived, expenses: f.expenses)
        #expect(archived.results.map(\.expenseTransactionId) == [f.grigliata.id])

        // Stesso totale della card Home (DashboardView.openCreditPairs).
        let homeTotal = DashboardView.openCreditPairs(splitIndex: index, transactions: f.transactions)
            .reduce(Decimal.zero) { $0 + $1.0.openCredit }
        #expect(homeTotal == open.openTotal)
    }

    @Test("Filtro: ricerca su spesa e persona ignora maiuscole e accenti")
    func filterSearchMatchesExpenseAndPerson() throws {
        let container = try makeContainer()
        let f = makeFixture(context: container.mainContext)
        let index = f.index

        let byExpense = index.creditList(segment: .open, expenses: f.expenses, query: "PIZZERIA")
        #expect(byExpense.results.map(\.expenseTransactionId) == [f.cena.id])
        #expect(byExpense.openTotal == Decimal(string: "26.66"))

        let byPerson = index.creditList(segment: .open, expenses: f.expenses, query: "lùca")
        #expect(byPerson.results.map(\.expenseTransactionId) == [f.regalo.id])

        let none = index.creditList(segment: .open, expenses: f.expenses, query: "nessuno")
        #expect(none.results.isEmpty)
        #expect(none.openTotal == 0)
    }

    @Test("Filtro: orfani esclusi, split non valido tra gli Aperti ma fuori dal totale, zero split = vuoto")
    func filterExcludesOrphansAndInvalid() throws {
        let container = try makeContainer()
        let f = makeFixture(context: container.mainContext)

        // Spesa eliminata: lo split resta orfano e non compare (A10).
        var expenses = f.expenses
        expenses.removeValue(forKey: f.regalo.id)
        let withoutRegalo = f.index.creditList(segment: .open, expenses: expenses)
        #expect(withoutRegalo.results.map(\.expenseTransactionId) == [f.cena.id])
        #expect(withoutRegalo.openTotal == Decimal(string: "26.66"))

        // Split non valido (quote oltre la spesa): «Da sistemare», visibile tra gli Aperti, non sommato.
        let rotta = Transaction(name: "Cena rotta", amount: 10, type: .uscita, date: date(2026, 11, 20))
        container.mainContext.insert(rotta)
        let invalid = Split(
            expenseTransactionId: rotta.id,
            mode: SplitLimits.modeCustom,
            participants: [SplitParticipant(name: "Zoe", owed: 50, order: 0)],
            createdAt: date(2026, 11, 20)
        )
        let index = SplitSnapshotAdapter.buildIndex(
            splits: f.splits + [invalid],
            payments: f.payments,
            transactions: f.transactions + [rotta],
            currencyCode: "EUR"
        )
        expenses = f.expenses
        expenses[rotta.id] = SplitCreditExpenseInfo(id: rotta.id, name: rotta.name, date: rotta.date, createdAt: rotta.createdAt)
        let open = index.creditList(segment: .open, expenses: expenses)
        #expect(open.results.contains { $0.expenseTransactionId == rotta.id && !$0.isValid })
        #expect(open.openTotal == Decimal(string: "64.16"))

        #expect(SplitIndex.empty.creditList(segment: .open, expenses: expenses) == .empty)
    }

    // MARK: - «Segna come da rimborsare»

    @Test("Segna come da rimborsare: solo uscite singole non già divise")
    func markForReimbursementEligibility() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let f = makeFixture(context: context)
        let index = f.index

        #expect(index.canMarkForReimbursement(f.normale))
        #expect(!index.canMarkForReimbursement(f.cena), "già divisa")
        #expect(!index.canMarkForReimbursement(f.rimborsoMarco), "entrata")

        let transfer = Transaction(name: "Giroconto", amount: 10, type: .uscita, isTransfer: true, transferGroupId: "g1")
        let recurring = Transaction(name: "Affitto", amount: 500, type: .uscita, templateId: UUID().uuidString)
        let legacyRecurring = Transaction(name: "Palestra", amount: 40, type: .uscita, recurringFrequency: "mensile")
        let tooBig = Transaction(name: "Enorme", amount: SplitLimits.maxAmount + 1, type: .uscita)
        let planned = Transaction(name: "Concerto", amount: 40, type: .uscita, date: date(2026, 12, 20), isDone: false)
        [transfer, recurring, legacyRecurring, tooBig, planned].forEach { context.insert($0) }

        #expect(!index.canMarkForReimbursement(transfer))
        #expect(!index.canMarkForReimbursement(recurring))
        #expect(!index.canMarkForReimbursement(legacyRecurring))
        #expect(!index.canMarkForReimbursement(tooBig))
        #expect(index.canMarkForReimbursement(planned), "caso 25: spesa pianificata dividibile")
        #expect(SplitIndex.empty.canMarkForReimbursement(f.normale), "zero split: ogni uscita singola è ammessa")
    }

    // MARK: - Promemoria: piano

    private func plan(
        _ f: Fixture,
        index: SplitIndex? = nil,
        days: Int = 7,
        hide: Bool = false,
        now: Date
    ) -> [SplitReminderRequest] {
        let idx = index ?? f.index
        let expenses = Dictionary(uniqueKeysWithValues: f.transactions.map {
            ($0.id, SplitReminderExpenseInfo(id: $0.id, name: $0.name, date: $0.date))
        })
        let createdAt = Dictionary(uniqueKeysWithValues: f.splits.map { ($0.id, $0.createdAt) })
        return SplitReminderPlanner.plan(
            index: idx,
            splitCreatedAt: createdAt,
            expenses: expenses,
            reminderDays: days,
            hideAmounts: hide,
            now: now,
            calendar: Self.calendar,
            money: { "\($0) €" }
        )
    }

    @Test("Promemoria: uno per credito aperto, alle 10:00 di max(createdAt, data spesa) + X giorni")
    func reminderPlanSchedulesOpenCreditsOnly() throws {
        let container = try makeContainer()
        let f = makeFixture(context: container.mainContext)
        let now = date(2026, 11, 20, hour: 9)

        let requests = plan(f, days: 7, now: now)
        let regaloSplit = f.splits[1].id
        let cenaSplit = f.splits[0].id
        #expect(requests.map(\.splitId) == [regaloSplit, cenaSplit])
        #expect(requests.map(\.identifier) == [
            "split-" + regaloSplit.uuidString.lowercased(),
            "split-" + cenaSplit.uuidString.lowercased()
        ])
        #expect(requests[0].fireDate == date(2026, 11, 25, hour: 10))
        #expect(requests[1].fireDate == date(2026, 12, 5, hour: 10))
        #expect(requests[1].body.contains("26.66"))
        #expect(requests[1].body.contains("Cena pizzeria"))
        #expect(!requests[1].body.contains("Anna"), "nessun nome di terzi nella notifica")

        // Data già passata: nessun promemoria (il 25/11 alle 10 è prima del 26/11).
        let later = plan(f, days: 7, now: date(2026, 11, 26))
        #expect(later.map(\.splitId) == [cenaSplit])

        // 14 e 30 giorni.
        #expect(plan(f, days: 14, now: now).first?.fireDate == date(2026, 12, 2, hour: 10))
        #expect(plan(f, days: 30, now: now).last?.fireDate == date(2026, 12, 28, hour: 10))
    }

    @Test("Promemoria: spento, valori non ammessi e oscura importi")
    func reminderPlanOffInvalidAndHidden() throws {
        let container = try makeContainer()
        let f = makeFixture(context: container.mainContext)
        let now = date(2026, 11, 20)

        #expect(plan(f, days: 0, now: now).isEmpty)
        #expect(plan(f, days: 5, now: now).isEmpty)
        #expect(plan(f, days: -7, now: now).isEmpty)

        let hidden = plan(f, days: 7, hide: true, now: now)
        #expect(!hidden.isEmpty)
        #expect(hidden.allSatisfy { !$0.body.contains("€") && !$0.body.contains("26.66") })

        #expect(SplitReminderPlanner.plan(
            index: .empty, splitCreatedAt: [:], expenses: [:], reminderDays: 7,
            hideAmounts: false, now: now, money: { "\($0)" }
        ).isEmpty)
    }

    @Test("Promemoria: credito saldato, archiviato o eliminato esce dal piano")
    func reminderPlanDropsClosedCredits() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let f = makeFixture(context: context)
        let now = date(2026, 11, 20)
        let cenaSplit = f.splits[0]
        #expect(plan(f, now: now).contains { $0.splitId == cenaSplit.id })

        // Saldato a mano (Anna perdonata).
        var participants = try #require(cenaSplit.decodedParticipants)
        participants[1].settledAt = date(2026, 11, 30)
        cenaSplit.setParticipants(participants)
        #expect(!plan(f, now: now).contains { $0.splitId == cenaSplit.id })

        // Riaperto e poi archiviato.
        participants[1].settledAt = nil
        cenaSplit.setParticipants(participants)
        #expect(plan(f, now: now).contains { $0.splitId == cenaSplit.id })
        cenaSplit.archivedAt = date(2026, 11, 30)
        #expect(!plan(f, now: now).contains { $0.splitId == cenaSplit.id })

        // Spesa eliminata: split orfano, nessun promemoria.
        cenaSplit.archivedAt = nil
        let withoutExpense = SplitSnapshotAdapter.buildIndex(
            splits: f.splits, payments: f.payments,
            transactions: f.transactions.filter { $0.id != f.cena.id }, currencyCode: "EUR"
        )
        #expect(!plan(f, index: withoutExpense, now: now).contains { $0.splitId == cenaSplit.id })
    }

    // MARK: - Promemoria: programmazione e annullo

    @MainActor
    final class FakeReminderCenter: SplitReminderNotificationCenter {
        var pending: [String: (title: String, body: String, components: DateComponents)] = [:]
        var removed: [[String]] = []
        var addCount = 0
        var failingIdentifiers: Set<String> = []

        func pendingIdentifiers() async -> [String] { Array(pending.keys) }

        func removePending(identifiers: [String]) {
            removed.append(identifiers.sorted())
            identifiers.forEach { pending.removeValue(forKey: $0) }
        }

        func add(identifier: String, title: String, body: String, fireComponents: DateComponents) async throws {
            addCount += 1
            if failingIdentifiers.contains(identifier) { throw CocoaError(.featureUnsupported) }
            pending[identifier] = (title, body, fireComponents)
        }
    }

    @Test("Scheduler: programma il piano, annulla i crediti chiusi e non tocca le altre notifiche")
    func schedulerSchedulesAndCancels() async throws {
        let container = try makeContainer()
        let f = makeFixture(context: container.mainContext)
        let center = FakeReminderCenter()
        center.pending["budget_x"] = ("Budget", "", DateComponents())
        center.pending["fixed_reminder"] = ("Fisse", "", DateComponents())
        center.pending["split-stale"] = ("vecchio", "", DateComponents())
        let scheduler = SplitReminderScheduler(center: center)
        let now = date(2026, 11, 20)

        let first = plan(f, now: now)
        await scheduler.apply(first, calendar: Self.calendar)
        #expect(Set(center.pending.keys) == Set(first.map(\.identifier) + ["budget_x", "fixed_reminder"]))
        let cenaId = SplitReminderPlanner.identifier(for: f.splits[0].id)
        let components = try #require(center.pending[cenaId]?.components)
        #expect(components.year == 2026 && components.month == 12 && components.day == 5)
        #expect(components.hour == 10 && components.minute == 0)

        // Stesso piano: nessuna chiamata al sistema.
        let addsBefore = center.addCount
        let removalsBefore = center.removed.count
        await scheduler.apply(first, calendar: Self.calendar)
        #expect(center.addCount == addsBefore)
        #expect(center.removed.count == removalsBefore)

        // Credito della cena archiviato: il suo promemoria viene annullato.
        f.splits[0].archivedAt = date(2026, 11, 30)
        let second = plan(f, now: now)
        await scheduler.apply(second, calendar: Self.calendar)
        #expect(center.pending[cenaId] == nil)
        #expect(Set(center.pending.keys) == Set(second.map(\.identifier) + ["budget_x", "fixed_reminder"]))

        // Impostazione spenta: piano vuoto, tutti i promemoria crediti annullati, le altre notifiche restano.
        await scheduler.apply([], calendar: Self.calendar)
        #expect(Set(center.pending.keys) == ["budget_x", "fixed_reminder"])
    }

    @Test("Scheduler: un errore di programmazione fa ritentare al giro successivo")
    func schedulerRetriesAfterFailure() async throws {
        let container = try makeContainer()
        let f = makeFixture(context: container.mainContext)
        let center = FakeReminderCenter()
        let scheduler = SplitReminderScheduler(center: center)
        let requests = plan(f, now: date(2026, 11, 20))
        let failing = try #require(requests.first?.identifier)
        center.failingIdentifiers = [failing]

        await scheduler.apply(requests, calendar: Self.calendar)
        #expect(center.pending[failing] == nil)

        center.failingIdentifiers = []
        await scheduler.apply(requests, calendar: Self.calendar)
        #expect(center.pending[failing] != nil)
        #expect(Set(center.pending.keys) == Set(requests.map(\.identifier)))
    }

    // MARK: - Condivisione

    @Test("Testo condivisione: singolo e multiplo con totale")
    func shareTextSingleAndMultiple() {
        let single = SplitShareText.message(
            personName: "Luca",
            lines: [.init(expenseName: "Regalo Leo", expenseDate: date(2026, 11, 18), remaining: 25)],
            money: { "\($0) €" }
        )
        #expect(single.contains("Luca"))
        #expect(single.contains("Regalo Leo"))
        #expect(single.contains("25 €"))

        let multi = SplitShareText.message(
            personName: "Anna",
            lines: [
                .init(expenseName: "Cena pizzeria", expenseDate: date(2026, 11, 28), remaining: Decimal(string: "26.66")!),
                .init(expenseName: "Biglietti concerto", expenseDate: date(2026, 11, 24), remaining: 20)
            ],
            money: { "\($0) €" }
        )
        #expect(multi.contains("46.66 €"))
        #expect(multi.contains("Cena pizzeria"))
        #expect(multi.contains("Biglietti concerto"))
        #expect(multi.components(separatedBy: "\n").count >= 3)

        #expect(SplitShareText.message(personName: "X", lines: [], money: { "\($0)" }).isEmpty)
    }

    @Test("Preferenza promemoria: predefinita spenta, valori non ammessi tornano a spento")
    func reminderPreferenceDefaults() throws {
        let suite = "s80k-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(SplitPreferences.reminderDays(defaults: defaults) == 0)
        defaults.set(14, forKey: SplitPreferences.reminderDaysKey)
        #expect(SplitPreferences.reminderDays(defaults: defaults) == 14)
        defaults.set(3, forKey: SplitPreferences.reminderDaysKey)
        #expect(SplitPreferences.reminderDays(defaults: defaults) == 0)
    }
}
